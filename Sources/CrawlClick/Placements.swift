// Placements for a mobile chat app, through the app's own backend.
//
// The app-backend contract (implemented by github.com/crawlclick/examples, partner-chat):
//   POST {backend}/crawlclick/decide   body: DecideRequest → the decision API's 200 body, unchanged
//   POST {backend}/crawlclick/confirm  body: {"decision_id": "…"} → {"outcome": "<ReceiptOutcome>"}
// The backend holds the partner key and the receipt key, signs `crawlclick-receipt-v1\n<decision_id>`
// and owns the receipt retries. The app only asks and reports what it showed.
//
// decide() follows the reference client: one short deadline, never retried, never throws. A slow,
// failing or odd answer is simply "no placement", so an ad can never hold up or break an answer.

import Foundation

public actor Placements {
    public nonisolated let backendBaseURL: URL
    private let transport: Transport
    private let headers: [String: String]
    private let decideTimeout: TimeInterval
    private let confirmTimeout: TimeInterval
    private let clock: CrawlClickClock
    private var confirmed: Set<String> = []

    /// - Parameters:
    ///   - backendBaseURL: your backend, never a crawlclick.com URL.
    ///   - transport: replace to add your own auth, pinning or logging.
    ///   - headers: sent with every request (for example your own session token). Never a CrawlClick key.
    ///   - decideTimeout: the latency budget for a placement; 400 ms by default.
    ///   - confirmTimeout: how long to wait for your backend's receipt outcome.
    /// - Throws: `CrawlClickConfigError` for a crawlclick.com URL or a key-like value.
    public init(backendBaseURL: URL,
                transport: Transport = URLSessionTransport(),
                headers: [String: String] = [:],
                decideTimeout: TimeInterval = 0.4,
                confirmTimeout: TimeInterval = 30,
                clock: CrawlClickClock = SystemClock()) throws {
        try ConfigGuard.validate(backendBaseURL: backendBaseURL, headers: headers)
        self.backendBaseURL = backendBaseURL
        self.transport = transport
        self.headers = headers
        self.decideTimeout = decideTimeout
        self.confirmTimeout = confirmTimeout
        self.clock = clock
    }

    /// Asks your backend for a placement. Returns `nil` on no fill, on any error and at the deadline.
    public func decide(_ request: DecideRequest = DecideRequest()) async -> Fill? {
        guard let body = try? JSONEncoder().encode(request) else { return nil }
        let httpRequest = HTTPRequest(url: endpoint("decide"), headers: requestHeaders(), body: body, timeout: decideTimeout)
        guard let response = await sendWithDeadline(httpRequest, seconds: decideTimeout), response.status == 200 else {
            return nil
        }
        return Placements.parseDecision(response.body)
    }

    /// Reports that `fill` was shown, so your backend signs and sends the receipt. Call it only after
    /// the placement was on screen with its disclosure; `SponsoredPassageView` does this for you.
    /// Idempotent per `decisionId`, skipped once `expiresAt` has passed, one retry on a transport failure.
    public func confirm(_ fill: Fill) async -> ConfirmResult {
        if confirmed.contains(fill.decisionId) { return .alreadyConfirmed }
        if Int64(clock.now().timeIntervalSince1970) >= fill.expiresAt { return .expired }
        confirmed.insert(fill.decisionId)

        guard let body = try? JSONEncoder().encode(["decision_id": fill.decisionId]) else { return .failed }
        let request = HTTPRequest(url: endpoint("confirm"), headers: requestHeaders(), body: body, timeout: confirmTimeout)
        for _ in 0..<2 {
            let response: HTTPResponse
            do {
                response = try await transport.send(request)
            } catch {
                continue // one more try on a transport failure; the backend owns every other retry
            }
            guard (200..<300).contains(response.status),
                  let parsed = try? JSONDecoder().decode(ConfirmResponse.self, from: response.body)
            else { return .failed }
            return .sent(ReceiptOutcome(rawValue: parsed.outcome))
        }
        return .failed
    }

    /// Whether `confirm` has been called for this decision.
    public func isConfirmed(_ decisionId: String) -> Bool {
        confirmed.contains(decisionId)
    }

    /// Parses a decision API 200 body. `nil` for `{"filled": false}` and for anything malformed.
    public static func parseDecision(_ body: Data) -> Fill? {
        guard let probe = try? JSONDecoder().decode(FilledProbe.self, from: body), probe.filled == true,
              let fill = try? JSONDecoder().decode(Fill.self, from: body),
              fill.sponsored, !fill.disclosure.passage.isEmpty
        else { return nil }
        return fill
    }

    private func endpoint(_ name: String) -> URL {
        backendBaseURL.appendingPathComponent("crawlclick").appendingPathComponent(name)
    }

    private func requestHeaders() -> [String: String] {
        var all = headers
        all["Content-Type"] = "application/json"
        all["Accept"] = "application/json"
        return all
    }

    private enum Race: Sendable {
        case response(HTTPResponse?)
        case deadline
    }

    private func sendWithDeadline(_ request: HTTPRequest, seconds: TimeInterval) async -> HTTPResponse? {
        let transport = self.transport
        let clock = self.clock
        return await withTaskGroup(of: Race.self) { group -> HTTPResponse? in
            group.addTask {
                do { return .response(try await transport.send(request)) } catch { return .response(nil) }
            }
            group.addTask {
                do {
                    try await clock.sleep(seconds: seconds)
                    return .deadline
                } catch {
                    return .response(nil)
                }
            }
            let first = await group.next() ?? .deadline
            group.cancelAll()
            if case let .response(response) = first { return response }
            return nil
        }
    }
}

private struct FilledProbe: Decodable {
    let filled: Bool?
}

private struct ConfirmResponse: Decodable {
    let outcome: String
}

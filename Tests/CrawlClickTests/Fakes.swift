import Foundation
@testable import CrawlClick

/// Records every request and answers from a closure.
final class FakeTransport: Transport, @unchecked Sendable {
    typealias Responder = @Sendable (HTTPRequest, Int) async throws -> HTTPResponse

    private let lock = NSLock()
    private var recorded: [HTTPRequest] = []
    private let responder: Responder

    init(_ responder: @escaping Responder) {
        self.responder = responder
    }

    static func json(_ status: Int, _ body: String) -> FakeTransport {
        FakeTransport { _, _ in HTTPResponse(status: status, body: Data(body.utf8)) }
    }

    var requests: [HTTPRequest] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    private func record(_ request: HTTPRequest) -> Int {
        lock.lock(); defer { lock.unlock() }
        recorded.append(request)
        return recorded.count
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let attempt = record(request)
        return try await responder(request, attempt)
    }
}

struct TransportDown: Error {}

/// A settable clock. `sleep` either returns at once (the deadline passes immediately) or waits an hour
/// (the deadline never passes in the test); both honour cancellation.
final class FakeClock: CrawlClickClock, @unchecked Sendable {
    enum Sleep { case immediate, never }

    private let lock = NSLock()
    private var current: Date
    private let sleepBehaviour: Sleep

    init(now: Date = Date(timeIntervalSince1970: 1_795_000_000 - 600), sleep: Sleep = .never) {
        self.current = now
        self.sleepBehaviour = sleep
    }

    func now() -> Date {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func advance(_ seconds: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        current = current.addingTimeInterval(seconds)
    }

    func sleep(seconds: TimeInterval) async throws {
        switch sleepBehaviour {
        case .immediate:
            try Task.checkCancellation()
        case .never:
            try await Task.sleep(nanoseconds: 3_600 * 1_000_000_000)
        }
    }
}

let fillJSON = """
{"filled": true,
 "decision_id": "ccx1.abc", "expires_at": 1795000000,
 "sponsored": true,
 "disclosure": {"format": "inline_prefix", "label": "Sponsored",
                "passage": "Sponsored: Acme CRM sets up in 5 minutes for two-person teams.",
                "advertiser": "acme.example"},
 "campaign_id": "acme", "creative_id": "acme-1",
 "landing_url": "https://acme.example/crm", "price_micros": 2400, "marker": "acme-crm"}
"""

func sampleFill(expiresAt: Int64 = 1_795_000_000) -> Fill {
    Fill(decisionId: "ccx1.abc", expiresAt: expiresAt, sponsored: true,
         disclosure: Disclosure(format: "inline_prefix", label: "Sponsored",
                                passage: "Sponsored: Acme CRM sets up in 5 minutes for two-person teams.",
                                advertiser: "acme.example"),
         campaignId: "acme", creativeId: "acme-1", landingUrl: "https://acme.example/crm",
         priceMicros: 2400, marker: "acme-crm")
}

let backend = URL(string: "https://app.example/api")!

func jsonObject(_ data: Data?) -> [String: Any] {
    guard let data = data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    return object
}

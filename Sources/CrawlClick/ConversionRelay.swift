// Optional: hand a captured click id to YOUR backend's `POST /crawlclick/conversion` route, which
// reports it to CrawlClick with the conversion key. Many advertisers instead report from their own
// order flow on the server, and do not need this.

import Foundation

public actor ConversionRelay {
    private let backendBaseURL: URL
    private let transport: Transport
    private let headers: [String: String]
    private let timeout: TimeInterval

    public init(backendBaseURL: URL,
                transport: Transport = URLSessionTransport(),
                headers: [String: String] = [:],
                timeout: TimeInterval = 10) throws {
        try ConfigGuard.validate(backendBaseURL: backendBaseURL, headers: headers)
        self.backendBaseURL = backendBaseURL
        self.transport = transport
        self.headers = headers
        self.timeout = timeout
    }

    /// Sends one click id to your backend. `true` when it answered 2xx. Invalid ids are never sent.
    public func send(clickId: String) async -> Bool {
        guard ClickCapture.isClickId(clickId),
              let body = try? JSONEncoder().encode(["click_id": clickId]) else { return false }
        var all = headers
        all["Content-Type"] = "application/json"
        let request = HTTPRequest(
            url: backendBaseURL.appendingPathComponent("crawlclick").appendingPathComponent("conversion"),
            headers: all, body: body, timeout: timeout)
        guard let response = try? await transport.send(request) else { return false }
        return (200..<300).contains(response.status)
    }
}

import Foundation
import XCTest
@testable import CrawlClick

final class PlacementsTests: XCTestCase {
    func testDecideReturnsTheFillUnchanged() async throws {
        let transport = FakeTransport.json(200, fillJSON)
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let fill = await placements.decide(DecideRequest(query: "best crm for a two-person startup", topics: ["crm"]))
        XCTAssertEqual(fill, sampleFill())
        XCTAssertEqual(fill?.priceMicros, 2400)
        XCTAssertEqual(fill?.disclosure.passage, "Sponsored: Acme CRM sets up in 5 minutes for two-person teams.")
    }

    func testDecidePostsToTheBackendDecideRoute() async throws {
        let transport = FakeTransport.json(200, #"{"filled": false}"#)
        let placements = try Placements(backendBaseURL: backend, transport: transport,
                                        headers: ["Authorization": "Bearer app-session"], clock: FakeClock())
        _ = await placements.decide(DecideRequest(query: "q", topics: ["crm"], safe: true))
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url.absoluteString, "https://app.example/api/crawlclick/decide")
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.headers["Content-Type"], "application/json")
        XCTAssertEqual(request.headers["Authorization"], "Bearer app-session")
        XCTAssertEqual(request.timeout, 0.4, accuracy: 0.0001)
        let body = jsonObject(request.body)
        XCTAssertEqual(body["query"] as? String, "q")
        XCTAssertEqual(body["topics"] as? [String], ["crm"])
        XCTAssertEqual(body["safe"] as? Bool, true)
        XCTAssertNil(body["url"], "unset fields are omitted")
    }

    func testNoFillIsNil() async throws {
        for body in [#"{"filled": false}"#, #"{"filled": false, "reason": "daily_fill_cap"}"#] {
            let placements = try Placements(backendBaseURL: backend, transport: FakeTransport.json(200, body), clock: FakeClock())
            let fill = await placements.decide()
            XCTAssertNil(fill)
        }
    }

    func testNon200AndMalformedAreNilAndNeverRetried() async throws {
        let cases: [(Int, String)] = [
            (401, #"{"error": "x", "code": "invalid_key"}"#),
            (429, #"{"error": "x", "code": "rate_limited"}"#),
            (400, #"{"error": "x", "code": "bad_request"}"#),
            (503, ""),
            (200, "not json"),
            (200, #"{"filled": true, "decision_id": "ccx1.abc"}"#),
            (200, #"{"filled": true}"#),
        ]
        for (status, body) in cases {
            let transport = FakeTransport.json(status, body)
            let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
            let fill = await placements.decide()
            XCTAssertNil(fill, "status \(status) body \(body)")
            XCTAssertEqual(transport.requests.count, 1, "decide is never retried")
        }
    }

    func testAFillWithoutSponsoredOrPassageIsRefused() {
        let notSponsored = fillJSON.replacingOccurrences(of: #""sponsored": true"#, with: #""sponsored": false"#)
        XCTAssertNil(Placements.parseDecision(Data(notSponsored.utf8)))
        let noPassage = fillJSON.replacingOccurrences(
            of: "Sponsored: Acme CRM sets up in 5 minutes for two-person teams.", with: "")
        XCTAssertNil(Placements.parseDecision(Data(noPassage.utf8)))
    }

    func testTransportFailureIsNil() async throws {
        let transport = FakeTransport { _, _ in throw TransportDown() }
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let fill = await placements.decide()
        XCTAssertNil(fill)
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testTheDeadlineWinsOverASlowBackend() async throws {
        let transport = FakeTransport { _, _ in
            try await Task.sleep(nanoseconds: 10 * 1_000_000_000)
            return HTTPResponse(status: 200, body: Data(fillJSON.utf8))
        }
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock(sleep: .immediate))
        let started = Date()
        let fill = await placements.decide()
        XCTAssertNil(fill)
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "the slow request was cancelled, not awaited")
    }

    func testConfirmPostsTheDecisionIdOnce() async throws {
        let transport = FakeTransport.json(200, #"{"outcome": "recorded"}"#)
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let first = await placements.confirm(sampleFill())
        XCTAssertEqual(first, .sent(.recorded))
        let second = await placements.confirm(sampleFill())
        XCTAssertEqual(second, .alreadyConfirmed)
        XCTAssertEqual(transport.requests.count, 1)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url.absoluteString, "https://app.example/api/crawlclick/confirm")
        XCTAssertEqual(jsonObject(request.body) as? [String: String], ["decision_id": "ccx1.abc"])
        let confirmed = await placements.isConfirmed("ccx1.abc")
        XCTAssertTrue(confirmed)
    }

    func testConfirmParsesEveryOutcome() async throws {
        let outcomes: [(String, ReceiptOutcome)] = [
            ("recorded", .recorded), ("duplicate", .duplicate), ("budget_exhausted", .budgetExhausted),
            ("expired", .expired), ("refused", .refused), ("gave_up", .gaveUp), ("something_new", .unknown("something_new")),
        ]
        for (raw, expected) in outcomes {
            let transport = FakeTransport.json(202, #"{"outcome": "\#(raw)"}"#)
            let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
            let result = await placements.confirm(sampleFill())
            XCTAssertEqual(result, .sent(expected))
        }
    }

    func testConfirmSkipsAnExpiredFill() async throws {
        let transport = FakeTransport.json(200, #"{"outcome": "recorded"}"#)
        let clock = FakeClock(now: Date(timeIntervalSince1970: 1_795_000_000))
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: clock)
        let result = await placements.confirm(sampleFill(expiresAt: 1_795_000_000))
        XCTAssertEqual(result, .expired)
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testConfirmRetriesOnceOnATransportFailure() async throws {
        let transport = FakeTransport { _, attempt in
            if attempt == 1 { throw TransportDown() }
            return HTTPResponse(status: 200, body: Data(#"{"outcome": "recorded"}"#.utf8))
        }
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let result = await placements.confirm(sampleFill())
        XCTAssertEqual(result, .sent(.recorded))
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testConfirmGivesUpAfterTwoTransportFailures() async throws {
        let transport = FakeTransport { _, _ in throw TransportDown() }
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let result = await placements.confirm(sampleFill())
        XCTAssertEqual(result, .failed)
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testConfirmDoesNotRetryAnHTTPError() async throws {
        let transport = FakeTransport.json(500, "")
        let placements = try Placements(backendBaseURL: backend, transport: transport, clock: FakeClock())
        let result = await placements.confirm(sampleFill())
        XCTAssertEqual(result, .failed)
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testConversionRelayPostsTheClickIdToTheBackend() async throws {
        let transport = FakeTransport.json(202, "{}")
        let relay = try ConversionRelay(backendBaseURL: backend, transport: transport)
        let sent = await relay.send(clickId: "3f9a0c4e1b7d42a8966e05c3d1f8ab27")
        XCTAssertTrue(sent)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.url.absoluteString, "https://app.example/api/crawlclick/conversion")
        XCTAssertEqual(jsonObject(request.body) as? [String: String], ["click_id": "3f9a0c4e1b7d42a8966e05c3d1f8ab27"])

        let invalid = await relay.send(clickId: "not-a-click")
        XCTAssertFalse(invalid)
        XCTAssertEqual(transport.requests.count, 1, "an invalid id is never sent")
    }
}

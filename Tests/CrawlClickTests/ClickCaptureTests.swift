import Foundation
import XCTest
@testable import CrawlClick

final class ClickCaptureTests: XCTestCase {
    private let click = "3f9a0c4e1b7d42a8966e05c3d1f8ab27"

    func testIsClickId() {
        XCTAssertTrue(ClickCapture.isClickId(click))
        XCTAssertTrue(ClickCapture.isClickId(click.uppercased()))
        XCTAssertFalse(ClickCapture.isClickId(String(click.dropLast())))
        XCTAssertFalse(ClickCapture.isClickId(click + "0"))
        XCTAssertFalse(ClickCapture.isClickId("3f9a0c4e1b7d42a8966e05c3d1f8ab2g"))
        XCTAssertFalse(ClickCapture.isClickId(" \(click)"))
        XCTAssertFalse(ClickCapture.isClickId(""))
    }

    func testCapturesFromTheDocumentedLandingURL() {
        let capture = ClickCapture(store: InMemoryClickStore(), clock: FakeClock())
        // The docs' example: the parameter goes before the fragment.
        let url = URL(string: "https://shop.example/p?ref=ai&cc_click=\(click)#top")!
        XCTAssertEqual(capture.capture(url), click)
        XCTAssertEqual(capture.pending(maxAge: 3_600).map(\.clickId), [click])
    }

    func testCapturesFromACustomSchemeDeepLink() {
        let capture = ClickCapture(store: InMemoryClickStore(), clock: FakeClock())
        XCTAssertEqual(capture.capture(URL(string: "shopapp://product/42?cc_click=\(click)")!), click)
    }

    func testIgnoresLinksWithoutAValidClick() {
        let store = InMemoryClickStore()
        let capture = ClickCapture(store: store, clock: FakeClock())
        XCTAssertNil(capture.capture(URL(string: "https://shop.example/p?ref=ai")!))
        XCTAssertNil(capture.capture(URL(string: "https://shop.example/p?cc_click=abc")!))
        XCTAssertNil(capture.capture(URL(string: "https://shop.example/p?cc_click=")!))
        XCTAssertTrue(store.load().isEmpty)
    }

    func testDeduplicatesAndKeepsTheFirstCaptureTime() {
        let clock = FakeClock()
        let capture = ClickCapture(store: InMemoryClickStore(), clock: clock)
        let url = URL(string: "https://shop.example/?cc_click=\(click)")!
        capture.capture(url)
        let first = clock.now()
        clock.advance(60)
        capture.capture(url)
        let pending = capture.pending(maxAge: 3_600)
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending.first?.capturedAt, first)
    }

    func testPendingDropsClicksOutsideTheWindow() {
        let clock = FakeClock()
        let store = InMemoryClickStore()
        let capture = ClickCapture(store: store, clock: clock)
        capture.capture(URL(string: "https://shop.example/?cc_click=\(click)")!)
        clock.advance(7_200)
        let other = String(repeating: "a", count: 32)
        capture.capture(URL(string: "https://shop.example/?cc_click=\(other)")!)
        XCTAssertEqual(capture.pending(maxAge: 3_600).map(\.clickId), [other])
        XCTAssertEqual(store.load().map(\.clickId), [other], "expired clicks are pruned")
    }

    func testConsumeReturnsFreshClicksAndForgetsAll() {
        let capture = ClickCapture(store: InMemoryClickStore(), clock: FakeClock())
        capture.capture(URL(string: "https://shop.example/?cc_click=\(click)")!)
        XCTAssertEqual(capture.consume(maxAge: 3_600).map(\.clickId), [click])
        XCTAssertTrue(capture.consume(maxAge: 3_600).isEmpty)
    }

    func testKeepsAtMostMaxStored() {
        let clock = FakeClock()
        let capture = ClickCapture(store: InMemoryClickStore(), clock: clock)
        for i in 0..<(ClickCapture.maxStored + 5) {
            let id = hexId(i)
            capture.capture(URL(string: "https://shop.example/?cc_click=\(id)")!)
        }
        let pending = capture.pending(maxAge: 3_600)
        XCTAssertEqual(pending.count, ClickCapture.maxStored)
        XCTAssertEqual(pending.first?.clickId, hexId(5))
    }

    func testUserDefaultsStoreRoundTrips() throws {
        let suite = "crawlclick-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsClickStore(defaults: defaults)
        let saved = [CapturedClick(clickId: click, capturedAt: Date(timeIntervalSince1970: 1_000))]
        store.save(saved)
        XCTAssertEqual(UserDefaultsClickStore(defaults: defaults).load(), saved)
    }
}

private func hexId(_ n: Int) -> String {
    let hex = String(n, radix: 16)
    return String(repeating: "0", count: 32 - hex.count) + hex
}

import Foundation
import XCTest
@testable import CrawlClick

final class VisibilityGateTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    func testFiresOnceAfterOneSecondHalfVisible() {
        var gate = VisibilityGate()
        gate.observe(fraction: 0.5, at: t0)
        XCTAssertFalse(gate.shouldFire(at: t0.addingTimeInterval(0.99)))
        XCTAssertTrue(gate.shouldFire(at: t0.addingTimeInterval(1.0)))
        XCTAssertFalse(gate.shouldFire(at: t0.addingTimeInterval(5)), "fires only once")
    }

    func testScrollingAwayResetsTheTimer() {
        var gate = VisibilityGate()
        gate.observe(fraction: 1, at: t0)
        gate.observe(fraction: 0.49, at: t0.addingTimeInterval(0.8))
        XCTAssertFalse(gate.shouldFire(at: t0.addingTimeInterval(1.2)))
        gate.observe(fraction: 0.9, at: t0.addingTimeInterval(1.5))
        XCTAssertFalse(gate.shouldFire(at: t0.addingTimeInterval(2.4)))
        XCTAssertTrue(gate.shouldFire(at: t0.addingTimeInterval(2.5)))
    }

    func testNeverFiresWhenBarelyVisible() {
        var gate = VisibilityGate()
        gate.observe(fraction: 0.3, at: t0)
        XCTAssertFalse(gate.shouldFire(at: t0.addingTimeInterval(60)))
    }

    func testVisibleFraction() {
        let viewport = ViewportRect(x: 0, y: 0, width: 400, height: 800)
        XCTAssertEqual(VisibilityGate.visibleFraction(of: ViewportRect(x: 0, y: 100, width: 400, height: 100), in: viewport), 1)
        XCTAssertEqual(VisibilityGate.visibleFraction(of: ViewportRect(x: 0, y: 750, width: 400, height: 100), in: viewport), 0.5)
        XCTAssertEqual(VisibilityGate.visibleFraction(of: ViewportRect(x: 0, y: 900, width: 400, height: 100), in: viewport), 0)
        XCTAssertEqual(VisibilityGate.visibleFraction(of: ViewportRect(x: 0, y: 0, width: 0, height: 0), in: viewport), 0)
    }
}

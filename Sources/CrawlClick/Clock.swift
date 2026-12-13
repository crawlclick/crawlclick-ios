import Foundation

/// Time, injectable so tests can control expiry, deadlines and attribution windows.
public protocol CrawlClickClock: Sendable {
    func now() -> Date
    /// Suspends for `seconds`. Must throw `CancellationError` promptly when the task is cancelled.
    func sleep(seconds: TimeInterval) async throws
}

public struct SystemClock: CrawlClickClock {
    public init() {}

    public func now() -> Date { Date() }

    public func sleep(seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }
}

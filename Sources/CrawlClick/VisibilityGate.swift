// The SDK's definition of "shown": at least half of the placement on screen, continuously, for at
// least one second. This is a client-side choice. The API only requires that you confirm what you
// showed, with its disclosure; the gate keeps a placement that scrolled past unseen from being
// confirmed. Pure logic, so it is tested without a UI.

import Foundation

public struct ViewportRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct VisibilityGate: Sendable {
    public static let minimumFraction = 0.5
    public static let minimumDuration: TimeInterval = 1.0

    public private(set) var visibleSince: Date?
    public private(set) var hasFired = false

    public init() {}

    /// Records how much of the placement is visible now (0…1).
    public mutating func observe(fraction: Double, at now: Date) {
        if fraction >= VisibilityGate.minimumFraction {
            if visibleSince == nil { visibleSince = now }
        } else {
            visibleSince = nil
        }
    }

    /// `true` exactly once: the first time the placement has been visible enough for long enough.
    public mutating func shouldFire(at now: Date) -> Bool {
        guard !hasFired, let since = visibleSince,
              now.timeIntervalSince(since) >= VisibilityGate.minimumDuration
        else { return false }
        hasFired = true
        return true
    }

    /// The fraction of `frame`'s area inside `viewport`.
    public static func visibleFraction(of frame: ViewportRect, in viewport: ViewportRect) -> Double {
        let area = frame.width * frame.height
        guard area > 0 else { return 0 }
        let width = min(frame.x + frame.width, viewport.x + viewport.width) - max(frame.x, viewport.x)
        let height = min(frame.y + frame.height, viewport.y + viewport.height) - max(frame.y, viewport.y)
        guard width > 0, height > 0 else { return 0 }
        return min(1, (width * height) / area)
    }
}

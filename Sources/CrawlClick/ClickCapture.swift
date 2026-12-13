// Keeping a CrawlClick Earn click until the person converts, for advertisers with an app.
//
// When a person taps an offer in the Earn app, CrawlClick sends them to the campaign's landing URL
// with `cc_click` (32 hexadecimal characters) added to the query. If that URL is one of your
// universal links, the app opens with it. Capture the click id there, keep it for your attribution
// window, and when the person converts hand it to YOUR backend, which posts `/v1/conversions` with
// its `cck_` key. The device never reports to CrawlClick: the conversion key is a server secret.
//
// Click ids are not secrets, so the default store is UserDefaults.

import Foundation

public struct CapturedClick: Codable, Equatable, Sendable {
    public let clickId: String
    public let capturedAt: Date

    public init(clickId: String, capturedAt: Date) {
        self.clickId = clickId
        self.capturedAt = capturedAt
    }
}

public protocol ClickStore: AnyObject, Sendable {
    func load() -> [CapturedClick]
    func save(_ clicks: [CapturedClick])
}

public final class InMemoryClickStore: ClickStore, @unchecked Sendable {
    private let lock = NSLock()
    private var clicks: [CapturedClick] = []

    public init() {}

    public func load() -> [CapturedClick] {
        lock.lock(); defer { lock.unlock() }
        return clicks
    }

    public func save(_ clicks: [CapturedClick]) {
        lock.lock(); defer { lock.unlock() }
        self.clicks = clicks
    }
}

public final class UserDefaultsClickStore: ClickStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "com.crawlclick.captured-clicks") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> [CapturedClick] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CapturedClick].self, from: data)) ?? []
    }

    public func save(_ clicks: [CapturedClick]) {
        if let data = try? JSONEncoder().encode(clicks) {
            defaults.set(data, forKey: key)
        }
    }
}

public final class ClickCapture: @unchecked Sendable {
    /// The query parameter CrawlClick adds to the landing URL.
    public static let parameter = "cc_click"
    /// Older clicks are dropped when more than this many are kept.
    public static let maxStored = 50

    private let store: ClickStore
    private let clock: CrawlClickClock
    private let lock = NSLock()

    public init(store: ClickStore = UserDefaultsClickStore(), clock: CrawlClickClock = SystemClock()) {
        self.store = store
        self.clock = clock
    }

    /// Exactly 32 hexadecimal characters (either case), as the conversions route requires.
    public static func isClickId(_ value: String) -> Bool {
        let utf8 = value.utf8
        guard utf8.count == 32 else { return false }
        return utf8.allSatisfy { byte in
            (48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte)
        }
    }

    /// Reads `cc_click` from a universal link or deep link and keeps it. Returns the click id, or `nil`
    /// when the URL has none or it is not a valid click id (such links did not come from the Earn app).
    @discardableResult
    public func capture(_ url: URL) -> String? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let value = items.first(where: { $0.name == ClickCapture.parameter })?.value,
              ClickCapture.isClickId(value)
        else { return nil }
        lock.lock(); defer { lock.unlock() }
        var clicks = store.load()
        if !clicks.contains(where: { $0.clickId == value }) {
            clicks.append(CapturedClick(clickId: value, capturedAt: clock.now()))
            if clicks.count > ClickCapture.maxStored {
                clicks.removeFirst(clicks.count - ClickCapture.maxStored)
            }
            store.save(clicks)
        }
        return value
    }

    /// Clicks captured within `maxAge` seconds (your attribution window), oldest first. Older ones are dropped.
    public func pending(maxAge: TimeInterval) -> [CapturedClick] {
        lock.lock(); defer { lock.unlock() }
        let fresh = freshClicks(maxAge: maxAge)
        store.save(fresh)
        return fresh
    }

    /// Returns the clicks within `maxAge` and forgets every stored click. Call it when the person
    /// converts, then send the ids to your backend.
    public func consume(maxAge: TimeInterval) -> [CapturedClick] {
        lock.lock(); defer { lock.unlock() }
        let fresh = freshClicks(maxAge: maxAge)
        store.save([])
        return fresh
    }

    private func freshClicks(maxAge: TimeInterval) -> [CapturedClick] {
        let cutoff = clock.now().addingTimeInterval(-maxAge)
        return store.load().filter { $0.capturedAt >= cutoff }
    }
}

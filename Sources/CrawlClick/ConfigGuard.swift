// Every CrawlClick credential is a server secret: the `ccp_` partner key, the Ed25519 receipt key and
// the `cck_` conversion key. Anything compiled into an app can be extracted from it, so a key in an
// app is a leaked key. This SDK therefore never talks to CrawlClick: its only peer is the app's own
// backend, which holds the keys and calls CrawlClick with @crawlclick/sdk (Node) or `crawlclick`
// (Python). The guard makes the mistake impossible to ship quietly: configuring a crawlclick.com URL,
// or anything that looks like a key, fails at initialisation.

import Foundation

public enum CrawlClickConfigError: Error, Equatable, Sendable {
    /// The backend URL is not an absolute http(s) URL with a host.
    case invalidBackendURL(String)
    /// The backend URL points at CrawlClick. Point it at your own backend instead.
    case crawlclickHost(String)
    /// A configured value looks like a CrawlClick key (`ccp_…`, `cck_…`). Keys stay on your server.
    case keyLikeValue(field: String)
}

public enum ConfigGuard {
    /// Prefixes of CrawlClick server-side keys.
    public static let keyPrefixes = ["ccp_", "cck_"]

    public static func looksLikeKey(_ value: String) -> Bool {
        let lowered = value.lowercased()
        return keyPrefixes.contains { lowered.contains($0) }
    }

    public static func isCrawlClickHost(_ host: String) -> Bool {
        var h = host.lowercased()
        while h.hasSuffix(".") { h.removeLast() }
        return h == "crawlclick.com" || h.hasSuffix(".crawlclick.com")
    }

    /// Validates a backend base URL and the extra headers the host app sends with every request.
    public static func validate(backendBaseURL: URL, headers: [String: String]) throws {
        let raw = backendBaseURL.absoluteString
        guard let scheme = backendBaseURL.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = backendBaseURL.host, !host.isEmpty
        else {
            throw CrawlClickConfigError.invalidBackendURL(raw)
        }
        if isCrawlClickHost(host) {
            throw CrawlClickConfigError.crawlclickHost(host)
        }
        if looksLikeKey(raw) {
            throw CrawlClickConfigError.keyLikeValue(field: "backendBaseURL")
        }
        for (name, value) in headers where looksLikeKey(name) || looksLikeKey(value) {
            throw CrawlClickConfigError.keyLikeValue(field: "headers[\(name)]")
        }
    }
}

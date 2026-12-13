// swift-tools-version:5.9
//
// CrawlClick for iOS and macOS. Two libraries:
//   - CrawlClick:   placements via your own backend, click capture, the config guard. Foundation only,
//                   so it also builds on Linux (CI runs its tests there).
//   - CrawlClickUI: the SwiftUI SponsoredPassageView. Wrapped in `#if canImport(SwiftUI)`.
// No third-party dependencies.

import PackageDescription

let package = Package(
    name: "CrawlClick",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "CrawlClick", targets: ["CrawlClick"]),
        .library(name: "CrawlClickUI", targets: ["CrawlClickUI"]),
    ],
    targets: [
        .target(name: "CrawlClick"),
        .target(name: "CrawlClickUI", dependencies: ["CrawlClick"]),
        .testTarget(name: "CrawlClickTests", dependencies: ["CrawlClick"]),
    ]
)

// The disclosure, rendered the way the partner contract requires (docs.crawlclick.com/partners/disclosure/):
// `disclosure.passage` exactly as written, as its own paragraph below your answer, never truncated,
// reworded or translated. "Sponsored:" is part of the sentence, so the label cannot be lost.
// You choose typography, colour and spacing around it.
//
// The view confirms the placement through `Placements.confirm` once it has been at least half on
// screen for at least a second (see VisibilityGate). Tapping it opens the fill's landing URL.

#if canImport(SwiftUI)
import SwiftUI
import CrawlClick
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@available(iOS 15.0, macOS 12.0, *)
public struct SponsoredPassageView: View {
    private let fill: Fill
    private let placements: Placements?
    private let viewport: CGRect?
    private let onConfirmed: ((ConfirmResult) -> Void)?

    @State private var gate = VisibilityGate()
    @State private var check: Task<Void, Never>?

    /// - Parameters:
    ///   - fill: the placement your backend returned.
    ///   - placements: confirms the placement once shown. Pass `nil` to confirm it yourself.
    ///   - viewport: the visible area in global coordinates. Defaults to the screen.
    ///   - onConfirmed: called with the confirm result.
    public init(fill: Fill, placements: Placements?, viewport: CGRect? = nil,
                onConfirmed: ((ConfirmResult) -> Void)? = nil) {
        self.fill = fill
        self.placements = placements
        self.viewport = viewport
        self.onConfirmed = onConfirmed
    }

    public var body: some View {
        let visible = rect(viewport ?? Self.defaultViewport())
        passage
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: VisibleFractionKey.self,
                        value: VisibilityGate.visibleFraction(of: rect(proxy.frame(in: .global)),
                                                              in: visible)
                    )
                }
            )
            .onPreferenceChange(VisibleFractionKey.self) { fraction in
                observe(fraction)
            }
            .onDisappear {
                observe(0)
            }
    }

    @ViewBuilder
    private var passage: some View {
        // `verbatim`: advertiser copy is never localised or parsed as Markdown.
        let text = Text(verbatim: fill.disclosure.passage)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        if let url = URL(string: fill.landingUrl) {
            Link(destination: url) { text }
                .accessibilityHint(Text(verbatim: "Opens \(fill.disclosure.advertiser)"))
        } else {
            text
        }
    }

    private func observe(_ fraction: Double) {
        gate.observe(fraction: fraction, at: Date())
        guard gate.visibleSince != nil, !gate.hasFired else {
            check?.cancel()
            check = nil
            return
        }
        guard check == nil else { return }
        check = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64((VisibilityGate.minimumDuration + 0.05) * 1_000_000_000))
            check = nil
            guard !Task.isCancelled, gate.shouldFire(at: Date()) else { return }
            guard let placements = placements else { return }
            let fill = self.fill
            let onConfirmed = self.onConfirmed
            Task {
                let result = await placements.confirm(fill)
                onConfirmed?(result)
            }
        }
    }

    private func rect(_ r: CGRect) -> ViewportRect {
        ViewportRect(x: Double(r.origin.x), y: Double(r.origin.y), width: Double(r.size.width), height: Double(r.size.height))
    }

    @MainActor
    private static func defaultViewport() -> CGRect {
        #if canImport(UIKit) && !os(watchOS) && !os(visionOS)
        return UIScreen.main.bounds
        #elseif canImport(AppKit)
        let size = NSScreen.main?.frame.size ?? .zero
        return CGRect(origin: .zero, size: size)
        #else
        return CGRect(x: 0, y: 0, width: 10_000, height: 10_000)
        #endif
    }
}

private struct VisibleFractionKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}
#endif

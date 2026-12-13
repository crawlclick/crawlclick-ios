// Example: a chat answer with a CrawlClick placement under it, and an advertiser app keeping the
// `cc_click` from an Earn click. Not compiled by the package: copy what you need into your app.
//
// Your backend implements the three routes in README.md ("Your backend") with @crawlclick/sdk or
// the `crawlclick` Python package. github.com/crawlclick/examples (partner-chat) is a reference one.

import SwiftUI
import CrawlClick
import CrawlClickUI

// MARK: - Partner chat app

@MainActor
final class ChatModel: ObservableObject {
    @Published var answer = ""
    @Published var fill: Fill?

    // Your own backend. Never a crawlclick.com URL, and never a CrawlClick key in the app.
    let placements = try! Placements(backendBaseURL: URL(string: "https://chat.example/api")!)

    func ask(_ question: String) async {
        answer = await generateAnswer(question)              // your model; finish the answer first
        fill = await placements.decide(DecideRequest(query: question))   // nil on no fill or any error
    }

    private func generateAnswer(_ question: String) async -> String {
        "For two people, pick a CRM with a free tier and a shared inbox."
    }
}

struct ChatAnswerView: View {
    @StateObject private var model = ChatModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.answer)
                if let fill = model.fill {
                    // Its own paragraph, below the answer, passage unchanged. Confirms once shown.
                    SponsoredPassageView(fill: fill, placements: model.placements)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .task { await model.ask("best crm for a two-person startup") }
    }
}

// MARK: - Advertiser app (CrawlClick Earn clicks)

struct ShopApp: App {
    private let clicks = ClickCapture()

    var body: some Scene {
        WindowGroup {
            Text("Shop")
                // Universal links to your landing URL arrive here with ?cc_click=…
                .onOpenURL { url in clicks.capture(url) }
        }
    }

    /// Call when the person converts. Your backend posts /v1/conversions with its cck_ key.
    func didPlaceOrder() async {
        guard let relay = try? ConversionRelay(backendBaseURL: URL(string: "https://shop.example/api")!) else { return }
        for click in clicks.consume(maxAge: 30 * 24 * 3_600) {   // your attribution window
            _ = await relay.send(clickId: click.clickId)
        }
    }
}

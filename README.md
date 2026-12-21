# CrawlClick for iOS

[![CI](https://github.com/crawlclick/crawlclick-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/crawlclick/crawlclick-ios/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/crawlclick/crawlclick-ios)](LICENSE)

Swift Package for apps that show CrawlClick placements or receive CrawlClick Earn clicks. It supports
iOS 15+ and macOS 12+, needs Swift 5.9, and has no third-party dependencies.

- **`CrawlClick`**: `Placements` (ask for a placement and confirm it once shown), `Fill`,
  `ClickCapture` (keep `cc_click` from a universal link), `ConversionRelay`, and the config guard.
  Foundation only.
- **`CrawlClickUI`**: `SponsoredPassageView`, a SwiftUI view that shows the disclosure exactly as
  required and confirms the placement once it has actually been on screen.

> **Status.** The partner decision API and the conversion postback are **Coming**: built and tested
> by CrawlClick, but not yet open to partners. See https://docs.crawlclick.com/start/status/.

## No CrawlClick key ever goes in your app

Every CrawlClick credential is a server secret: the `ccp_…` partner key, your Ed25519 receipt
signing key and the `cck_…` conversion key. Anything compiled into an app can be extracted from it.
**This SDK never calls CrawlClick.** Its only network peer is **your own backend**. Your backend holds
the keys and calls CrawlClick with [`@crawlclick/sdk`](https://github.com/crawlclick/crawlclick-js)
or [`crawlclick` for Python](https://github.com/crawlclick/crawlclick-python).

The SDK enforces this when you initialise it. `Placements` and `ConversionRelay` throw
`CrawlClickConfigError` if the backend URL is a `crawlclick.com` host, or if the URL or any header
contains something that looks like a key (`ccp_`, `cck_`).

## Install

Swift Package Manager, from GitHub (no tagged release yet, so pin `main` until `0.1.0` is tagged):

```swift
.package(url: "https://github.com/crawlclick/crawlclick-ios", branch: "main")
```

Then add `CrawlClick` and, for the view, `CrawlClickUI` to your target. In Xcode, use
**File → Add Package Dependencies…** with the same URL.

## Your backend

Your backend implements up to three routes. The SDK calls them and nothing else.
[`crawlclick/examples`](https://github.com/crawlclick/examples) (`partner-chat`) is a working
reference.

| Route | Body | Backend does | Answers |
|---|---|---|---|
| `POST /crawlclick/decide` | `DecideRequest` (`query`, `topics`, `url`, `safe`, all optional) | Calls `POST /v1/decide` with your partner key | The decision API's `200` body, unchanged |
| `POST /crawlclick/confirm` | `{"decision_id": "…"}` | Signs `crawlclick-receipt-v1\n<decision_id>`, posts `/v1/decide/receipts`, and owns the retries | `{"outcome": "recorded" \| "duplicate" \| "budget_exhausted" \| "expired" \| "refused" \| "gave_up"}` |
| `POST /crawlclick/conversion` (optional) | `{"click_id": "<32 hex>"}` | Posts `/v1/conversions` with your conversion key | Any 2xx |

Routes resolve against the base URL you pass, so `https://chat.example/api` becomes
`https://chat.example/api/crawlclick/decide`. Add your own app authentication with `headers:`, or
replace the `Transport`.

## Show a placement (chat apps)

```swift
import CrawlClick
import CrawlClickUI

let placements = try Placements(backendBaseURL: URL(string: "https://chat.example/api")!)

// After your answer is complete:
let fill = await placements.decide(DecideRequest(query: question, topics: ["crm"]))

// In your view, below the answer:
if let fill {
    SponsoredPassageView(fill: fill, placements: placements)
}
```

- `decide` waits at most 400 ms (`decideTimeout:`) and is never retried. It never throws. On no fill,
  an error, a non-`200` or a timeout it returns `nil`, so an ad can never delay or break an answer.
- **Disclosure is a condition of payment.** `SponsoredPassageView` shows `disclosure.passage`
  verbatim, as its own paragraph, never truncated. "Sponsored:" is part of the sentence. Put it below
  your answer, never between your own sentences. Never feed the passage to your model to work into
  the answer, and never reword or translate it. See
  [Show the disclosure](https://docs.crawlclick.com/partners/disclosure/). Style the font, colour and
  spacing as you like. Tapping it opens `landing_url`.
- **"Shown" means:** at least half the view on screen, continuously, for at least one second. Then
  the view calls `confirm` once. This is the SDK's choice, not an API rule: the API asks only that you
  confirm what you showed. If you render the placement yourself, call
  `await placements.confirm(fill)` when it has been shown. `confirm` is idempotent per `decision_id`,
  skips an expired fill, and retries once on a transport failure. Your backend owns every other retry.
- Money is integer micro-dollars: `fill.priceMicros` is `Int64`.

## Keep a CrawlClick Earn click (advertiser apps)

When a person taps your offer in the CrawlClick Earn app, they land on your campaign's landing URL
with `cc_click` (32 hexadecimal characters) in the query. If that URL is one of your universal links,
your app opens with it:

```swift
let clicks = ClickCapture()          // UserDefaults by default; click ids are not secrets

.onOpenURL { url in clicks.capture(url) }

// When the person converts, hand the ids to your backend, which reports them to CrawlClick:
let relay = try ConversionRelay(backendBaseURL: URL(string: "https://shop.example/api")!)
for click in clicks.consume(maxAge: attributionWindow) {
    _ = await relay.send(clickId: click.clickId)
}
```

The device never reports to CrawlClick. Many advertisers report from their order flow on the server
instead, and then use only `ClickCapture`. Links without a valid `cc_click` did not come from the
Earn app, and the SDK does not keep them. See
[Conversion postback](https://docs.crawlclick.com/advertisers/conversions/).

## Testing

```bash
swift test
```

The tests are hermetic: a fake `Transport` and a fake `CrawlClickClock`, with no network. CI runs
them on macOS and Linux and builds both libraries for the iOS Simulator.

## Links

- Developer docs: https://docs.crawlclick.com ([`llms.txt`](https://docs.crawlclick.com/llms.txt))
- Decision API: https://docs.crawlclick.com/partners/decide/
- Other SDKs: [Android](https://github.com/crawlclick/crawlclick-android) ·
  [Flutter](https://github.com/crawlclick/crawlclick-flutter) ·
  [Node](https://github.com/crawlclick/crawlclick-js) ·
  [Python](https://github.com/crawlclick/crawlclick-python)
- Security: report privately, see [SECURITY.md](https://github.com/crawlclick/.github/blob/main/SECURITY.md)

Pricing and partner terms are at https://www.crawlclick.com/pricing/. CrawlClick bills for confirmed
serves and does not promise any click or outcome from them.

## Releasing

1. Record changes under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md).
2. To release, rename that section to `## [X.Y.Z] - YYYY-MM-DD` (the current `## Unreleased (0.1.0)` heading must become `## [0.1.0] - YYYY-MM-DD` for the first release) and merge it.
3. Tag and push: `git tag vX.Y.Z && git push origin vX.Y.Z`.

The release workflow publishes a GitHub Release with that changelog section as its notes, and fails if the section is missing.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

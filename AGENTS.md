# AGENTS.md: crawlclick-ios

For a coding agent that is adding CrawlClick to an iOS or macOS app, or changing this SDK.

## Integrating it into an app

1. **Never put a CrawlClick key in the app.** That includes `ccp_` partner keys, receipt signing keys
   and `cck_` conversion keys. They belong on the app's backend. `Placements(backendBaseURL:)` points
   at the app's own backend, which implements `/crawlclick/decide`, `/crawlclick/confirm` and,
   optionally, `/crawlclick/conversion` (see README.md, "Your backend"). The SDK throws
   `CrawlClickConfigError` for a crawlclick.com URL or a key-like value. Do not work around it.
2. **Finish the answer, then call `decide`.** Show `SponsoredPassageView` below the answer. Do not pass
   the passage to a language model, and do not reword, translate, truncate or restyle it into the
   answer's own sentences.
3. **Confirm only what was shown.** `SponsoredPassageView` confirms automatically. If you draw the
   placement yourself, call `placements.confirm(fill)` only after it was visibly on screen with its
   "Sponsored:" text.
4. **For advertisers:** call `ClickCapture.capture(url)` in `onOpenURL` (or in the scene delegate's
   universal-link handler). Report conversions from the server.
5. Treat money as integer micro-dollars (`Int64`). Do not convert to `Double` for display maths.
6. Never promise users or advertisers clicks, citations or rankings in copy you write around it.

Docs: https://docs.crawlclick.com (machine-readable: https://docs.crawlclick.com/llms.txt).

## Changing this SDK

- Every field, route and code mirrors `contracts/decision-api.md` in the CrawlClick API and the docs
  at docs.crawlclick.com. Do not add a field the API does not have.
- `Sources/CrawlClick` must build with Foundation alone on Linux. Put UIKit, AppKit and SwiftUI only
  in `Sources/CrawlClickUI`, behind `#if canImport(SwiftUI)`.
- Keep the Android (`crawlclick-android`) and Flutter (`crawlclick-flutter`) SDKs on the same surface
  and behaviour: the 400 ms decide deadline, no decide retry, one transport retry on confirm, and
  the 50%/1 s "shown" rule.
- Tests are hermetic: use `FakeTransport` and `FakeClock`. Run `swift test` before you commit.
- Record user-visible changes in CHANGELOG.md.

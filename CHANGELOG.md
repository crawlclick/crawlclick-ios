# Changelog

## [Unreleased]

## Unreleased (0.1.0)

- `Placements`: `decide` through your backend's `/crawlclick/decide`, with a 400 ms deadline, no
  retry, and `nil` on any failure. `confirm` through `/crawlclick/confirm`: idempotent per
  `decision_id`, skipped after `expires_at`, and one retry on a transport failure.
- `Fill`, `Disclosure` and `DecideRequest`, mirroring decision API version 1. `priceMicros` is `Int64`.
- `ClickCapture` keeps `cc_click` from universal links (exactly 32 hex characters) in a `ClickStore`
  (UserDefaults or in-memory). `ConversionRelay` sends a click to your backend's
  `/crawlclick/conversion`.
- `ConfigGuard` refuses crawlclick.com backend URLs and key-like values (`ccp_`, `cck_`).
- `CrawlClickUI.SponsoredPassageView` shows the passage verbatim and confirms after 50% visibility
  for 1 s (`VisibilityGate`).

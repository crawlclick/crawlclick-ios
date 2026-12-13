// Types mirroring the CrawlClick decision API (contracts/decision-api.md, version 1). Your backend
// passes the decision API's 200 body through unchanged, so these are the decision API's own shapes.
// Money is integer micro-dollars (`priceMicros`), never floating point.

import Foundation

/// What to ask a placement for. Every field is optional. The decision API's limits apply:
/// `query` ≤ 500 characters, `topics` ≤ 30 entries of ≤ 60 characters each.
public struct DecideRequest: Encodable, Equatable, Sendable {
    public var query: String?
    public var topics: [String]?
    /// Your own reference to where the answer appears.
    public var url: String?
    /// `false` keeps campaigns that exclude unsafe contexts out.
    public var safe: Bool?

    public init(query: String? = nil, topics: [String]? = nil, url: String? = nil, safe: Bool? = nil) {
        self.query = query
        self.topics = topics
        self.url = url
        self.safe = safe
    }
}

public struct Disclosure: Codable, Equatable, Sendable {
    /// Always `inline_prefix`: the label is inside the sentence.
    public let format: String
    /// Always `Sponsored`.
    public let label: String
    /// The sentence to show, unchanged, with `Sponsored: ` in front.
    public let passage: String
    /// Who is paying: the landing URL's host, lower-cased, without `www.`.
    public let advertiser: String

    public init(format: String, label: String, passage: String, advertiser: String) {
        self.format = format
        self.label = label
        self.passage = passage
        self.advertiser = advertiser
    }
}

/// A filled decision. Show `disclosure.passage` as written; confirm only what you showed.
public struct Fill: Codable, Equatable, Sendable {
    /// Opaque (`ccx1.…`). Pass it back exactly as returned.
    public let decisionId: String
    /// Unix seconds. Confirm before this; the SDK skips confirming an expired fill.
    public let expiresAt: Int64
    public let sponsored: Bool
    public let disclosure: Disclosure
    public let campaignId: String
    public let creativeId: String
    public let landingUrl: String
    /// Integer micro-dollars (1 USD = 1 000 000).
    public let priceMicros: Int64
    public let marker: String

    enum CodingKeys: String, CodingKey {
        case decisionId = "decision_id"
        case expiresAt = "expires_at"
        case sponsored
        case disclosure
        case campaignId = "campaign_id"
        case creativeId = "creative_id"
        case landingUrl = "landing_url"
        case priceMicros = "price_micros"
        case marker
    }

    public init(decisionId: String, expiresAt: Int64, sponsored: Bool, disclosure: Disclosure, campaignId: String,
                creativeId: String, landingUrl: String, priceMicros: Int64, marker: String) {
        self.decisionId = decisionId
        self.expiresAt = expiresAt
        self.sponsored = sponsored
        self.disclosure = disclosure
        self.campaignId = campaignId
        self.creativeId = creativeId
        self.landingUrl = landingUrl
        self.priceMicros = priceMicros
        self.marker = marker
    }
}

/// What the receipt route said, as your backend reports it in `{"outcome": "…"}`.
public enum ReceiptOutcome: Equatable, Sendable {
    case recorded
    case duplicate
    case budgetExhausted
    case expired
    case refused
    case gaveUp
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue {
        case "recorded": self = .recorded
        case "duplicate": self = .duplicate
        case "budget_exhausted": self = .budgetExhausted
        case "expired": self = .expired
        case "refused": self = .refused
        case "gave_up": self = .gaveUp
        default: self = .unknown(rawValue)
        }
    }
}

public enum ConfirmResult: Equatable, Sendable {
    /// Your backend answered with an outcome.
    case sent(ReceiptOutcome)
    /// This fill was already confirmed (or a confirm is in flight). Nothing was sent.
    case alreadyConfirmed
    /// `expiresAt` has passed. Nothing was sent.
    case expired
    /// The backend could not be reached, or did not answer with an outcome.
    case failed
}

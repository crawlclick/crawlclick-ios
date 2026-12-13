import Foundation
import XCTest
@testable import CrawlClick

final class ConfigGuardTests: XCTestCase {
    private func url(_ s: String) -> URL { URL(string: s)! }

    func testRefusesCrawlClickHosts() {
        for raw in ["https://api.crawlclick.com", "https://crawlclick.com/x", "https://decide.CrawlClick.com/",
                    "http://api.crawlclick.com.:8080"] {
            XCTAssertThrowsError(try Placements(backendBaseURL: url(raw)), raw) { error in
                guard case CrawlClickConfigError.crawlclickHost = error else {
                    return XCTFail("\(raw): \(error)")
                }
            }
        }
    }

    func testAcceptsLookalikesThatAreNotCrawlClick() throws {
        for raw in ["https://notcrawlclick.com", "https://crawlclick.com.example.net", "http://localhost:8787"] {
            XCTAssertNoThrow(try Placements(backendBaseURL: url(raw)), raw)
        }
    }

    func testRefusesKeyLikeValues() {
        XCTAssertThrowsError(try Placements(backendBaseURL: url("https://app.example/api?key=ccp_live_123"))) { error in
            XCTAssertEqual(error as? CrawlClickConfigError, .keyLikeValue(field: "backendBaseURL"))
        }
        XCTAssertThrowsError(try Placements(backendBaseURL: backend, headers: ["Authorization": "Bearer ccp_abc"])) { error in
            XCTAssertEqual(error as? CrawlClickConfigError, .keyLikeValue(field: "headers[Authorization]"))
        }
        XCTAssertThrowsError(try ConversionRelay(backendBaseURL: backend, headers: ["X-Key": "CCK_abc"])) { error in
            XCTAssertEqual(error as? CrawlClickConfigError, .keyLikeValue(field: "headers[X-Key]"))
        }
    }

    func testRefusesNonHTTPURLs() {
        for raw in ["ftp://app.example", "file:///tmp/x"] {
            XCTAssertThrowsError(try Placements(backendBaseURL: url(raw)), raw) { error in
                guard case CrawlClickConfigError.invalidBackendURL = error else {
                    return XCTFail("\(raw): \(error)")
                }
            }
        }
    }
}

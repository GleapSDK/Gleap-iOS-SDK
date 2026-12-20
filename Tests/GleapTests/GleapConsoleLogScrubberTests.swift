import ObjectiveC
import XCTest
@testable import Gleap

final class GleapConsoleLogScrubberTests: XCTestCase {
    private typealias ScrubLine = @convention(c) (AnyClass, Selector, NSString?) -> NSString

    private func scrub(_ line: String?) throws -> String {
        let cls: AnyClass = try XCTUnwrap(NSClassFromString("GleapConsoleLogScrubber"))
        let selector = NSSelectorFromString("scrubLine:")
        let method = try XCTUnwrap(class_getClassMethod(cls, selector))
        let fn = unsafeBitCast(method_getImplementation(method), to: ScrubLine.self)
        return fn(cls, selector, line as NSString?) as String
    }

    func testScrubsBearerAndBasicTokens() throws {
        let bearer = try scrub("Auth failed for Bearer eyAbc123-._~+/= in request")
        XCTAssertTrue(bearer.contains("Bearer [REDACTED]"))
        XCTAssertFalse(bearer.contains("eyAbc123"))

        let basic = try scrub("Header Basic dXNlcjpwYXNz sent")
        XCTAssertTrue(basic.contains("Basic [REDACTED]"))
        XCTAssertFalse(basic.contains("dXNlcjpwYXNz"))
    }

    func testScrubsJWTs() throws {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signature123456"
        let scrubbed = try scrub("Received token \(jwt) from server")
        XCTAssertTrue(scrubbed.contains("[REDACTED_JWT]"))
        XCTAssertFalse(scrubbed.contains("eyJhbGciOiJIUzI1NiJ9"))
        XCTAssertFalse(scrubbed.contains("signature123456"))
    }

    func testScrubsSensitiveHeadersAndKeyValuesAndJSON() throws {
        let headerLine = try scrub("Authorization: secret-val, Cookie: sid=abc123; Gleap-Grant: g123")
        XCTAssertFalse(headerLine.contains("secret-val"))
        XCTAssertFalse(headerLine.contains("sid=abc123"))
        XCTAssertFalse(headerLine.contains("g123"))

        let kvLine = try scrub("login failed api_key=myKey123&password=myPass!456&user=alice")
        XCTAssertFalse(kvLine.contains("myKey123"))
        XCTAssertFalse(kvLine.contains("myPass!456"))
        XCTAssertTrue(kvLine.contains("user=alice"))

        let jsonLine = try scrub(#"payload {"password":"top-secret","user":"alice"}"#)
        XCTAssertFalse(jsonLine.contains("top-secret"))
        XCTAssertTrue(jsonLine.contains(#""user":"alice""#))
    }

    func testLeavesNormalLinesUntouchedAndHandlesNilOrEmpty() throws {
        XCTAssertEqual(try scrub(nil), "")
        XCTAssertEqual(try scrub(""), "")
        let normal = "Loaded 42 items in 120ms for screen CheckoutViewController"
        XCTAssertEqual(try scrub(normal), normal)
    }

    func testGleapLogScrubsBufferedEntries() {
        let helper = GleapConsoleLogHelper.sharedInstance()
        let uniqueMarker = "scrubber-check-\(UUID().uuidString)"
        helper.log("\(uniqueMarker) Bearer superSecretToken999 password=hunter2", andLogLevel: INFO)
        let entries = helper.getBufferedConsoleLogs() as? [[String: Any]] ?? []
        let matched = entries.first { ($0["log"] as? String)?.contains(uniqueMarker) == true }
        XCTAssertNotNil(matched)
        let message = matched?["log"] as? String ?? ""
        XCTAssertFalse(message.contains("superSecretToken999"))
        XCTAssertFalse(message.contains("hunter2"))
        XCTAssertTrue(message.contains("[REDACTED]"))
    }
}

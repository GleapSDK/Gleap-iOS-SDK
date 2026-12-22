import ObjectiveC
import XCTest
@testable import Gleap

/// The console scrubber every Gleap SDK shares: each case is an input and the exact text that must come out.
final class GleapConsoleLogScrubberTests: XCTestCase {
    private typealias ScrubLogText = @convention(c) (AnyClass, Selector, NSString?) -> NSString

    static let contract: [(String, String)] = [
        ("Cookie: sid=abc123; refresh=SECRET2", "Cookie: [REDACTED]"),
        ("Set-Cookie: sid=abc123; Path=/; HttpOnly\nnext line", "Set-Cookie: [REDACTED]\nnext line"),
        ("{\"cookie\":\"sid=abc123\",\"a\":1}", "{\"cookie\":\"[REDACTED]\",\"a\":1}"),
        ("{\"set-cookie\":[\"sid=abc123; Path=/\"],\"a\":1}", "{\"set-cookie\":[REDACTED],\"a\":1}"),
        ("{\"x-api-key\":\"abc123\"}", "{\"x-api-key\":\"[REDACTED]\"}"),
        ("{\"password\":\"my secret pass\"}", "{\"password\":\"[REDACTED]\"}"),
        ("{\"password\":\"pa\\\"ss\",\"a\":1}", "{\"password\":\"[REDACTED]\",\"a\":1}"),
        ("{\"password\":\"cut off he", "{\"password\":\"[REDACTED]\""),
        ("{\\\"password\\\":\\\"hunter2\\\",\\\"a\\\":1}", "{\\\"password\\\":\\\"[REDACTED]\\\",\\\"a\\\":1}"),
        ("{password: 'hunter2', a: 1}", "{password: '[REDACTED]', a: 1}"),
        ("db_password=hunter2 ok", "db_password=[REDACTED] ok"),
        ("newPassword: hunter2", "newPassword: [REDACTED]"),
        ("accessToken=abc.def", "accessToken=[REDACTED]"),
        ("clientSecret: abc", "clientSecret: [REDACTED]"),
        ("GET https://a.com/x?token=abc123&tab=1", "GET https://a.com/x?token=[REDACTED]&tab=1"),
        ("https://a.com/cb#access_token=abc&state=1", "https://a.com/cb#access_token=[REDACTED]&state=1"),
        ("postgres://user:pass@db/x", "postgres://***@db/x"),
        ("Authorization: Bearer abcdefgh1234", "Authorization: [REDACTED]"),
        ("curl -H 'Authorization: Bearer abcdefgh1234' -H 'Accept: json'", "curl -H 'Authorization: [REDACTED]' -H 'Accept: json'"),
        ("{authorization: \"Basic dXNlcjpwYXNz\"}", "{authorization: \"[REDACTED]\"}"),
        ("using bearer abcdefgh1234 now", "using bearer [REDACTED] now"),
        ("sent Basic dXNlcjpwYXNz", "sent Basic [REDACTED]"),
        ("jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.abc-DEF_1 end", "jwt [REDACTED] end"),
        ("-----BEGIN RSA PRIVATE KEY-----\nMIIabc\n-----END RSA PRIVATE KEY----- after", "[REDACTED] after"),
        ("Basic information is required", "Basic information is required"),
        ("Bearer authentication failed.", "Bearer authentication failed."),
        ("password: undefined", "password: undefined"),
        ("{\"hasPassword\":true,\"password\":null}", "{\"hasPassword\":true,\"password\":null}"),
        ("{\"password\":[\"must be 8 characters\"]}", "{\"password\":[\"must be 8 characters\"]}"),
        ("secretary: Bob, token count: 5", "secretary: Bob, token count: 5"),
        ("mail me@example.com, see https://a.com/p@2x.png?q=1#top", "mail me@example.com, see https://a.com/p@2x.png?q=1#top"),
        // A value named only "token" is masked when it looks like a credential.
        ("token=abc123", "token=[REDACTED]"),
        ("token: abc123", "token: [REDACTED]"),
        ("{\"token\":\"abc123\"}", "{\"token\":\"[REDACTED]\"}"),
        ("{'token': 'abc123'}", "{'token': '[REDACTED]'}"),
        ("{\\\"token\\\":\\\"abc123\\\",\\\"a\\\":1}", "{\\\"token\\\":\\\"[REDACTED]\\\",\\\"a\\\":1}"),
        ("{token: 'abc123', a: 1}", "{token: '[REDACTED]', a: 1}"),
        ("{\"token\":\"cut0ff", "{\"token\":\"[REDACTED]\""),
        ("{\"token\":\"qWxhZGRpbjpvcGVu\"}", "{\"token\":\"[REDACTED]\"}"),
        ("User(id=7, token=abc123)", "User(id=7, token=[REDACTED])"),
        ("Login ok, Token: 1|Qx7abcDEF", "Login ok, Token: [REDACTED]"),
        ("token: 482913 sent", "token: [REDACTED] sent"),
        // Parser messages, errors, counts, durations and addresses stay readable.
        ("token: undefined", "token: undefined"),
        ("{\"token\":null}", "{\"token\":null}"),
        ("{\"token\":\"\"}", "{\"token\":\"\"}"),
        ("https://a.com/x?mytoken=abc", "https://a.com/x?mytoken=abc"),
        ("https://a.com/x?mytoken=abc123", "https://a.com/x?mytoken=abc123"),
        ("Unexpected token: }", "Unexpected token: }"),
        ("Unexpected token '<', \"<!DOCTYPE \"... is not valid JSON", "Unexpected token '<', \"<!DOCTYPE \"... is not valid JSON"),
        ("Unexpected token: keyword (const)", "Unexpected token: keyword (const)"),
        ("Unexpected token: \"export\"", "Unexpected token: \"export\""),
        ("Unexpected token: VALUE_NUMBER_INT", "Unexpected token: VALUE_NUMBER_INT"),
        ("Failed to get token: java.io.IOException: SERVICE_NOT_AVAILABLE", "Failed to get token: java.io.IOException: SERVICE_NOT_AVAILABLE"),
        ("Failed to get token: 401 Unauthorized", "Failed to get token: 401 Unauthorized"),
        ("token: 5", "token: 5"),
        ("{\"token\":1523}", "{\"token\":1523}"),
        ("token: 35ms", "token: 35ms"),
        ("{\"tokens\":128000,\"tokenCount\":128000}", "{\"tokens\":128000,\"tokenCount\":128000}"),
        ("{\"token_type\":\"bearer\",\"expires_in\":3600}", "{\"token_type\":\"bearer\",\"expires_in\":3600}"),
        ("{\"token\":\"expired\"}", "{\"token\":\"expired\"}"),
        ("{\"token\":\"The token field is required.\"}", "{\"token\":\"The token field is required.\"}"),
        ("{\"token\":[\"This field is required.\"]}", "{\"token\":[\"This field is required.\"]}"),
        ("Requesting token: https://a.com/oauth2/token", "Requesting token: https://a.com/oauth2/token"),
        ("{\"token\":\"https://a.com/oauth2/token\"}", "{\"token\":\"https://a.com/oauth2/token\"}"),
        // Swift prints an optional as Optional("..."): the value inside follows the same rules.
        ("password: Optional(\"hunter22\")", "password: Optional(\"[REDACTED]\")"),
        ("token: Optional(\"abc123\")", "token: Optional(\"[REDACTED]\")"),
        ("Authorization: Optional(\"Bearer abcdefgh1234\")", "Authorization: Optional(\"[REDACTED]\")"),
        ("[\"password\": Optional(\"hunter22\"), \"a\": 1]", "[\"password\": Optional(\"[REDACTED]\"), \"a\": 1]"),
        ("token: Optional(\"expired\")", "token: Optional(\"expired\")"),
        ("user: Optional(\"Anna\")", "user: Optional(\"Anna\")"),
        ("password: nil", "password: nil"),
        ("", ""),
    ]

    private func scrub(_ text: String?) throws -> String {
        let cls: AnyClass = try XCTUnwrap(NSClassFromString("GleapConsoleLogScrubber"))
        let selector = NSSelectorFromString("scrubLogText:")
        let method = try XCTUnwrap(class_getClassMethod(cls, selector))
        let fn = unsafeBitCast(method_getImplementation(method), to: ScrubLogText.self)
        return fn(cls, selector, text as NSString?) as String
    }

    func testEveryContractCaseGivesExactlyTheExpectedText() throws {
        for (input, expected) in Self.contract {
            XCTAssertEqual(try scrub(input), expected, "input: \(input)")
        }
        XCTAssertEqual(try scrub(nil), "")
    }

    func testGleapLogEntriesAreScrubbedAfterTheyAreCut() {
        let helper = GleapConsoleLogHelper.sharedInstance()
        let marker = "scrubber-\(UUID().uuidString)"
        // The secret starts before the 1,000 character limit and runs past it.
        let message = marker + String(repeating: "x", count: 1000 - marker.count - 20) + " password=hunter2hunter2hunter2"
        helper.log(message, andLogLevel: INFO)
        let entries = helper.getBufferedConsoleLogs() as? [[String: Any]] ?? []
        let logged = entries.compactMap { $0["log"] as? String }.first { $0.hasPrefix(marker) }
        let text = try? XCTUnwrap(logged)
        XCTAssertEqual(text?.hasSuffix("password=[REDACTED]… [truncated]"), true, text ?? "")
        XCTAssertEqual(text?.contains("hunter"), false)
    }
}

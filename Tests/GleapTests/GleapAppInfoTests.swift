import XCTest
@testable import Gleap

/// The app's version and build, sent with session start and identify so the dashboard can target
/// contacts by the app version they run.
final class GleapAppInfoTests: GleapNetworkTestCase {
    private func appInfo(from info: [String: Any]?) throws -> [String: String] {
        let appInfoClass: AnyObject = try XCTUnwrap(NSClassFromString("GleapAppInfo"))
        let selector = NSSelectorFromString("appInfoFromInfoDictionary:")
        XCTAssertTrue(appInfoClass.responds(to: selector), "GleapAppInfo has no appInfoFromInfoDictionary:")
        let result = appInfoClass.perform(selector, with: info.map { $0 as NSDictionary })?.takeUnretainedValue()
        return try XCTUnwrap(result as? [String: String])
    }

    /// What the host of this test run reports about itself, read the way the App Store reads it.
    private var thisAppInfo: [String: String] {
        var expected: [String: String] = [:]
        let info = Bundle.main.infoDictionary ?? [:]
        if let version = (info["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty {
            expected["version"] = version
        }
        if let build = (info["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !build.isEmpty {
            expected["build"] = build
        }
        return expected
    }

    private func startSession() -> Bool? {
        let result = GleapBox<Bool>()
        GleapSessionHelper.sharedInstance().startSession { success in
            result.value = success
        }
        waitUntil { result.value != nil }
        return result.value
    }

    func testReadsTheVersionAndBuildFromTheInfoDictionary() throws {
        XCTAssertEqual(try appInfo(from: ["CFBundleShortVersionString": "2.52.0", "CFBundleVersion": "11"]),
                       ["version": "2.52.0", "build": "11"])
        XCTAssertEqual(try appInfo(from: ["CFBundleShortVersionString": " 2.10.1 ", "CFBundleVersion": "620"]),
                       ["version": "2.10.1", "build": "620"])
        XCTAssertEqual(try appInfo(from: ["CFBundleShortVersionString": "3.0"]), ["version": "3.0"])
    }

    func testLeavesOutMissingEmptyOrMalformedValues() throws {
        XCTAssertEqual(try appInfo(from: nil), [:])
        XCTAssertEqual(try appInfo(from: [:]), [:])
        XCTAssertEqual(try appInfo(from: ["CFBundleShortVersionString": "", "CFBundleVersion": "  "]), [:])
        XCTAssertEqual(try appInfo(from: ["CFBundleShortVersionString": 2, "CFBundleVersion": ["11"]]), [:])
    }

    func testSessionStartSendsTheAppVersion() throws {
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-new", gleapHash: "ghash-new"))

        XCTAssertEqual(startSession(), true)

        let body = try XCTUnwrap(GleapStubURLProtocol.requests(path: "/sessions").first?.json)
        XCTAssertEqual(body["app"] as? [String: String], thisAppInfo)
        XCTAssertEqual(body["platform"] as? String, "iOS")
    }

    func testIdentifySendsNoAppVersion() throws {
        // A token-only identify carries no contact fields; session start reports the version.
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        GleapStubURLProtocol.stub("POST", "/sessions/identify",
                                  Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1"]))

        Gleap.identifyContact("user-1", andData: nil)

        let body = try XCTUnwrap(waitForRequest("/sessions/identify")?.json)
        XCTAssertNil(body["app"])
        XCTAssertEqual(body["userId"] as? String, "user-1")
    }

    func testIdentifyKeepsTheAppsOwnAppAttribute() throws {
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        GleapStubURLProtocol.stub("POST", "/sessions/identify",
                                  Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1"]))
        let user = GleapUserProperty()
        user.customData = ["app": "driver"]

        Gleap.identifyContact("user-1", andData: user)

        let body = try XCTUnwrap(waitForRequest("/sessions/identify")?.json)
        XCTAssertEqual(body["app"] as? String, "driver")
    }

    func testASessionHandedOverByTheMessengerSendsTheAppVersion() throws {
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-handed", gleapHash: "ghash-handed"))

        GleapSessionHelper.sharedInstance().adoptSession(withId: "gid-handed", hash: "ghash-handed")

        let body = try XCTUnwrap(waitForRequest("/sessions")?.json)
        XCTAssertEqual(body["app"] as? [String: String], thisAppInfo)
        XCTAssertEqual(body["platform"] as? String, "iOS")
    }
}

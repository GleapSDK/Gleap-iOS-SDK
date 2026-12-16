import XCTest
@testable import Gleap

/// Records the push group calls and logs the user out once, at the moment the SDK unregisters
/// `logoutOnUnregister`: the SDK does that while it handles a session answer, after it checked for
/// a logout and before it stores the session.
private final class GleapLogoutDuringAnswerDelegate: NSObject, GleapDelegate {
    private let lock = NSLock()
    private var registered: [String] = []
    private var loggedOut = false
    let logoutOnUnregister: String

    init(logoutOnUnregister: String) {
        self.logoutOnUnregister = logoutOnUnregister
    }

    var registeredGroups: [String] {
        lock.lock()
        defer { lock.unlock() }
        return registered
    }

    func registerPushMessageGroup(_ pushMessageGroup: String) {
        lock.lock()
        registered.append(pushMessageGroup)
        lock.unlock()
    }

    func unregisterPushMessageGroup(_ pushMessageGroup: String) {
        lock.lock()
        let logOut = !loggedOut && pushMessageGroup == logoutOnUnregister
        if logOut {
            loggedOut = true
        }
        lock.unlock()
        if logOut {
            Gleap.clearIdentity()
        }
    }
}

/// A logout while a session answer is on its way or being handled: the user who logged out never
/// comes back, and the next session is a fresh guest.
final class GleapLogoutWhileAnsweringTests: GleapNetworkTestCase {
    private var logoutDelegate: GleapLogoutDuringAnswerDelegate?

    override func tearDown() {
        logoutDelegate = nil
        super.tearDown()
    }

    /// Answers `POST /sessions` (the restart after the logout) with a fresh guest.
    private func stubFreshGuestSession() {
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-fresh", gleapHash: "ghash-fresh"))
    }

    /// The fresh guest session arrived, and the logged-out user's session never came back.
    private func assertTheLoggedOutUserStaysOut(registeredGroups: () -> [String], file: StaticString = #filePath, line: UInt = #line) {
        let sessions = GleapSessionHelper.sharedInstance()
        XCTAssertTrue(waitUntil { sessions.currentSession?.gleapId == "gid-fresh" }, "The fresh guest session never arrived", file: file, line: line)
        // A late answer for the logged-out user would land now.
        spin(0.5)
        XCTAssertEqual(sessions.currentSession?.gleapId, "gid-fresh", file: file, line: line)
        XCTAssertNil(sessions.currentSession?.userId, file: file, line: line)
        XCTAssertFalse(Gleap.isUserIdentified(), file: file, line: line)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "gleapId"), "gid-fresh", file: file, line: line)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "gleapHash"), "ghash-fresh", file: file, line: line)
        XCTAssertFalse(registeredGroups().contains("gleapuser-ghash-user"),
                       "The push group of the user who logged out was registered again", file: file, line: line)
    }

    func testALogoutWhileTheIdentifyAnswerIsHandledKeepsTheUserLoggedOut() throws {
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        let delegate = GleapLogoutDuringAnswerDelegate(logoutOnUnregister: "gleapuser-ghash-guest")
        logoutDelegate = delegate
        Gleap.sharedInstance().delegate = delegate
        GleapStubURLProtocol.stub("POST", "/sessions/identify",
                                  Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1"]))
        stubFreshGuestSession()

        Gleap.identifyContact("user-1", andData: nil, andUserHash: "user-hash-1")

        XCTAssertNotNil(waitForRequest("/sessions/identify"))
        assertTheLoggedOutUserStaysOut(registeredGroups: { delegate.registeredGroups })
    }

    func testALogoutWhileTheSessionStartIsOnItsWayKeepsTheUserLoggedOut() throws {
        UserDefaults.standard.set("gid-user", forKey: "gleapId")
        UserDefaults.standard.set("ghash-user", forKey: "gleapHash")
        // The start sends the stored user; the restart after the logout sends no identity.
        GleapStubURLProtocol.stub("POST", "/sessions") { request in
            guard request.header("Gleap-Id") == "gid-user" else {
                return Self.sessionReply(gleapId: "gid-fresh", gleapHash: "ghash-fresh")
            }
            Gleap.clearIdentity()
            return Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1"])
        }

        GleapSessionHelper.sharedInstance().startSession { _ in }

        assertTheLoggedOutUserStaysOut(registeredGroups: { self.spy.calls("registerPushMessageGroup").compactMap { $0.payload as? String } })
    }

    func testALogoutWhileAContactUpdateIsOnItsWayKeepsTheUserLoggedOut() throws {
        installSession(gleapId: "gid-user", gleapHash: "ghash-user", userId: "user-1")
        GleapStubURLProtocol.stub("POST", "/sessions/partialupdate") { _ in
            Gleap.clearIdentity()
            return Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1", "plan": "Pro"])
        }
        stubFreshGuestSession()
        let update = GleapUserProperty()
        update.plan = "Pro"

        Gleap.updateContact(update)

        XCTAssertNotNil(waitForRequest("/sessions/partialupdate"))
        assertTheLoggedOutUserStaysOut(registeredGroups: { self.spy.calls("registerPushMessageGroup").compactMap { $0.payload as? String } })
    }

    func testALogoutWhileAHandedOverSessionIsOnItsWayKeepsTheUserLoggedOut() throws {
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        // The handover asks for the widget's session; the restart after the logout sends no identity.
        GleapStubURLProtocol.stub("POST", "/sessions") { request in
            guard request.header("Gleap-Id") == "gid-user" else {
                return Self.sessionReply(gleapId: "gid-fresh", gleapHash: "ghash-fresh")
            }
            Gleap.clearIdentity()
            return Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user")
        }

        GleapSessionHelper.sharedInstance().adoptSession(withId: "gid-user", hash: "ghash-user")

        XCTAssertNotNil(waitForRequest("/sessions") { $0.header("Gleap-Id") == "gid-user" })
        assertTheLoggedOutUserStaysOut(registeredGroups: { self.spy.calls("registerPushMessageGroup").compactMap { $0.payload as? String } })
    }
}

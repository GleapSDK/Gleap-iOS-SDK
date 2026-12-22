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

/// Pauses a logout that runs on its own thread inside its push group unregister, and records the
/// push groups, so a session answer can be handled while the logout is under way.
private final class GleapPausingLogoutDelegate: NSObject, GleapDelegate {
    static let logoutThreadKey = "GleapPausingLogoutDelegate.logout"
    let logoutPaused = DispatchSemaphore(value: 0)
    let resumeLogout = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    /// Push group calls in order: the group and whether it was registered (or unregistered).
    private var calls: [(group: String, registered: Bool)] = []

    /// The push groups whose last call registered them.
    var activeGroups: [String] {
        lock.lock()
        defer { lock.unlock() }
        var active: [String] = []
        for call in calls {
            active.removeAll { $0 == call.group }
            if call.registered {
                active.append(call.group)
            }
        }
        return active
    }

    func registerPushMessageGroup(_ pushMessageGroup: String) {
        lock.lock()
        calls.append((pushMessageGroup, true))
        lock.unlock()
    }

    func unregisterPushMessageGroup(_ pushMessageGroup: String) {
        lock.lock()
        calls.append((pushMessageGroup, false))
        lock.unlock()
        if Thread.current.threadDictionary[Self.logoutThreadKey] != nil {
            logoutPaused.signal()
            _ = resumeLogout.wait(timeout: .now() + 10)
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

    /// Answers arrive one after the other on the main queue: once one more request is answered, every
    /// answer that was on its way before it was handled.
    private func waitForEarlierAnswers(file: StaticString = #filePath, line: UInt = #line) {
        let answered = GleapBox<Bool>()
        GleapSessionHelper.sharedInstance().startSession { _ in answered.value = true }
        XCTAssertTrue(waitUntil { answered.value == true }, "The probe session start was never answered", file: file, line: line)
    }

    /// The fresh guest session arrived, and the logged-out user's session never came back.
    private func assertTheLoggedOutUserStaysOut(registeredGroups: () -> [String], file: StaticString = #filePath, line: UInt = #line) {
        let sessions = GleapSessionHelper.sharedInstance()
        XCTAssertTrue(waitUntil { sessions.currentSession?.gleapId == "gid-fresh" }, "The fresh guest session never arrived", file: file, line: line)
        waitForEarlierAnswers(file: file, line: line)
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

    func testALogoutRunningWhileTheIdentifyAnswerArrivesUnregistersEveryGroupOfTheUser() throws {
        installSession(gleapId: "gid-guest", gleapHash: "ghash-guest")
        let delegate = GleapPausingLogoutDelegate()
        Gleap.sharedInstance().delegate = delegate
        // The identify's answer goes out only once the logout (on its own thread) is under way.
        GleapStubURLProtocol.stub("POST", "/sessions/identify") { _ in
            let logout = Thread {
                Thread.current.threadDictionary[GleapPausingLogoutDelegate.logoutThreadKey] = true
                Gleap.clearIdentity()
            }
            logout.start()
            _ = delegate.logoutPaused.wait(timeout: .now() + 10)
            return Self.sessionReply(gleapId: "gid-user", gleapHash: "ghash-user", extra: ["userId": "user-1"])
        }
        stubFreshGuestSession()

        Gleap.identifyContact("user-1", andData: nil, andUserHash: "user-hash-1")

        XCTAssertNotNil(waitForRequest("/sessions/identify"))
        // The identify's answer is handled while the logout waits, then the logout goes on.
        let sessions = GleapSessionHelper.sharedInstance()
        XCTAssertTrue(waitUntil { !sessions.run(whenContactSettled: {}) }, "The identify was never answered")
        delegate.resumeLogout.signal()
        XCTAssertTrue(waitUntil { sessions.currentSession?.gleapId == "gid-fresh" }, "The fresh guest session never arrived")
        waitForEarlierAnswers()
        XCTAssertFalse(delegate.activeGroups.contains("gleapuser-ghash-user"),
                       "The push group of the user who logged out stayed registered")
        XCTAssertFalse(Gleap.isUserIdentified())
    }
}

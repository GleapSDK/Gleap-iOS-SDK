import XCTest
@testable import Gleap

/// Feature switches the dashboard controls through the remote config.
final class GleapRemoteConfigTests: GleapNetworkTestCase {
    override func tearDown() {
        GleapConsoleLogHelper.sharedInstance().consoleLogDisabled = false
        Gleap.stopNetworkRecording()
        GleapReplayHelper.sharedInstance().stop()
        GleapUIOverlayHelper.sharedInstance().showButtonExternalOverwrite = false
        super.tearDown()
    }

    private func stubConfig(_ flowConfig: [String: Any]) {
        GleapStubURLProtocol.stub("GET", "/config/\(Self.sdkKey)", .json(["flowConfig": flowConfig, "projectActions": ["bug": ["title": "Report a bug"]]]))
    }

    /// Loads the config and waits until it has been applied.
    private func load(_ flowConfig: [String: Any], reload: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let marker = UUID().uuidString
        var config = flowConfig
        config["testMarker"] = marker
        stubConfig(config)
        if reload {
            GleapConfigHelper.sharedInstance().reload()
        } else {
            GleapConfigHelper.sharedInstance().run()
        }
        let applied = waitUntil {
            (GleapConfigHelper.sharedInstance().config as NSDictionary?)?["testMarker"] as? String == marker
        }
        XCTAssertTrue(applied, "config was not applied", file: file, line: line)
        // The rest of the config is applied on the same pass; give it a moment to finish.
        spin(0.2)
    }

    func testConfigIsRequestedForTheProjectAndLanguage() throws {
        load([:])

        let request = try XCTUnwrap(GleapStubURLProtocol.requests(path: "/config/\(Self.sdkKey)").first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.url.host, "api.gleap.test")
        let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(query.first { $0.name == "lang" }?.value, GleapTranslationHelper.sharedInstance().language)
    }

    func testNetworkLogSwitchesReachTheRecorder() {
        let recorder = GleapHttpTrafficRecorder.shared()!
        load(["enableNetworkLogs": false])
        XCTAssertFalse(recorder.isRecording)

        load(["enableNetworkLogs": true, "networkLogPropsToIgnore": ["secret"], "networkLogBlacklist": ["blocked.example"]])

        XCTAssertTrue(recorder.isRecording)
        XCTAssertEqual(recorder.networkLogPropsToIgnore as? [String], ["secret"])
        XCTAssertEqual(recorder.blacklist as? [String], ["blocked.example"])
    }

    func testTheAppsStopWinsOverTheConfigUntilTheAppStartsAgain() {
        let recorder = GleapHttpTrafficRecorder.shared()!
        load(["enableNetworkLogs": true])
        XCTAssertTrue(recorder.isRecording)

        // setLanguage and the session recovery reload the config without telling the app.
        Gleap.stopNetworkRecording()
        load(["enableNetworkLogs": true], reload: true)
        XCTAssertFalse(recorder.isRecording, "the app's stop survives a reload")

        Gleap.startNetworkRecording()
        XCTAssertTrue(recorder.isRecording)
        load(["enableNetworkLogs": true], reload: true)
        XCTAssertTrue(recorder.isRecording)
    }

    func testReplaySwitch() {
        let replays = GleapReplayHelper.sharedInstance()

        load(["enableReplays": true, "replaysInterval": 7])
        XCTAssertTrue(replays.running)
        XCTAssertEqual(replays.timerInterval, 7)

        load(["enableReplays": false])
        XCTAssertFalse(replays.running)
    }

    func testReplaysKeepRecordingWhenStartedAgain() {
        let replays = GleapReplayHelper.sharedInstance()
        let recording = { (replays.replayTimer as Timer?)?.isValid == true }

        replays.start()
        XCTAssertTrue(waitUntil(recording))

        // Going to the background stops the timer; coming back (or a new config) starts again.
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        XCTAssertFalse(recording())
        replays.start()

        XCTAssertTrue(waitUntil(recording), "the replays record again")
        XCTAssertTrue(replays.running)
    }

    func testActivationMethodsComeFromTheConfigUnlessTheAppSetsThem() {
        load(["activationMethodShake": true, "activationMethodScreenshotGesture": false])
        XCTAssertTrue(Gleap.isActivationMethodActive(SHAKE))
        XCTAssertFalse(Gleap.isActivationMethodActive(SCREENSHOT))

        Gleap.setActivationMethods([NSNumber(value: SCREENSHOT.rawValue)])
        load(["activationMethodShake": true, "activationMethodScreenshotGesture": false])
        XCTAssertFalse(Gleap.isActivationMethodActive(SHAKE), "methods set by the app are kept")
        XCTAssertTrue(Gleap.isActivationMethodActive(SCREENSHOT))

        Gleap.setActivationMethods([])
        Gleap.setAutoActivationMethodsDisabled()
        load(["activationMethodShake": true])
        XCTAssertFalse(Gleap.isActivationMethodActive(SHAKE), "disabled auto activation ignores the config")
    }

    func testButtonVisibilityFollowsTheConfigUnlessTheAppOverridesIt() {
        let overlay = GleapUIOverlayHelper.sharedInstance()
        overlay.showButtonExternalOverwrite = false

        load(["feedbackButtonPosition": "BUTTON_NONE"])
        XCTAssertFalse(overlay.showButton)

        load(["feedbackButtonPosition": "BOTTOM_RIGHT"])
        XCTAssertTrue(overlay.showButton)

        Gleap.showFeedbackButton(true)
        load(["feedbackButtonPosition": "BUTTON_NONE"])
        XCTAssertTrue(overlay.showButton, "showFeedbackButton wins over the config")
    }

    /// Projects from before the setting existed have no position: the button stuck to the left edge.
    func testAButtonWithoutAPositionGoesToTheBottomRight() {
        for config in [["color": "#485BFF"], ["feedbackButtonPosition": NSNull()]] as [[String: Any]] {
            load(config)
            let window = UIWindow(frame: UIScreen.main.bounds)
            let button = GleapFeedbackButton(frame: .zero)
            window.addSubview(button)
            button.applyConfig()
            window.layoutIfNeeded()

            XCTAssertEqual(button.frame.maxX, window.bounds.maxX - 20, accuracy: 0.5, "\(config)")
            XCTAssertEqual(button.frame.maxY, window.bounds.maxY - window.safeAreaInsets.bottom - 20, accuracy: 0.5, "\(config)")
        }
    }

    func testTheAppIsToldOnceThatTheConfigLoaded() {
        load(["enableReplays": false])
        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 1 })
        XCTAssertEqual(spy.calls("configLoaded").count, 1)
        XCTAssertEqual((spy.calls("configLoaded").first?.payload as? [String: Any])?["enableReplays"] as? Bool, false)

        load(["enableReplays": false], reload: true)

        spin(0.3)
        XCTAssertEqual(spy.calls("configLoaded").count, 1, "a reload does not report the config again")
        XCTAssertEqual(spy.calls("initialized").count, 1)
    }

    func testTheAppIsToldOnTheMainThread() {
        load(["enableReplays": false])

        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 1 })
        XCTAssertEqual(spy.calls("configLoaded").map(\.onMainThread), [true])
        XCTAssertEqual(spy.calls("initialized").map(\.onMainThread), [true])
    }

    func testAReloadTellsTheAppWhenTheFirstLoadFailed() {
        // An offline start: the config never loads, the app is not told.
        GleapStubURLProtocol.stub("GET", "/config/\(Self.sdkKey)", .failure(.notConnectedToInternet))
        GleapConfigHelper.sharedInstance().run()
        XCTAssertNotNil(waitForRequest("/config/\(Self.sdkKey)"))
        spin(0.3)
        XCTAssertTrue(spy.calls("configLoaded").isEmpty)

        // The session recovery reloads the config: now the app hears about it, once.
        load(["enableReplays": false], reload: true)
        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 1 })
        load(["enableReplays": false], reload: true)

        spin(0.3)
        XCTAssertEqual(spy.calls("configLoaded").count, 1)
        XCTAssertEqual(spy.calls("initialized").count, 1)
    }

    /// The deprecated `initialize(withToken:)`, called through the runtime so the build stays warning-free.
    private func initializeWithDeprecatedToken(_ token: String) {
        _ = (Gleap.self as AnyObject).perform(NSSelectorFromString("initializeWithToken:"), with: token)
    }

    private func initializeCallbacks(_ spy: GleapDelegateSpy) -> [String] {
        spy.calls.map(\.name).filter { $0 == "configLoaded" || $0 == "initialized" }
    }

    func testInitializingAgainWithTheSameKeyTellsTheNewDelegateWithoutLoadingAgain() {
        Gleap.sharedInstance().initialized = 0
        GleapConsoleLogHelper.sharedInstance().consoleLogDisabled = true
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-1", gleapHash: "ghash-1"))
        stubConfig(["enableReplays": false])

        Gleap.initialize(withProjectId: Self.sdkKey)
        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 1 })

        // A reloaded JavaScript context sets its own delegate and initializes again.
        let reloaded = GleapDelegateSpy()
        Gleap.sharedInstance().delegate = reloaded
        Gleap.initialize(withProjectId: Self.sdkKey)

        XCTAssertTrue(waitUntil { reloaded.calls("initialized").count == 1 })
        spin(0.5)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/sessions").count, 1, "no new session")
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/config/\(Self.sdkKey)").count, 1, "no new config load")
        XCTAssertEqual(initializeCallbacks(reloaded), ["configLoaded", "initialized"])
        XCTAssertEqual(reloaded.calls.filter { $0.name == "configLoaded" || $0.name == "initialized" }.map(\.onMainThread), [true, true])
        XCTAssertEqual((reloaded.calls("configLoaded").first?.payload as? [String: Any])?["enableReplays"] as? Bool, false,
                       "the loaded config")
        XCTAssertEqual(initializeCallbacks(spy), ["configLoaded", "initialized"], "the earlier delegate is not told again")

        // Every further initialize with the key tells the delegate once more, also through the
        // deprecated initialize(withToken:), which is the same call.
        initializeWithDeprecatedToken(Self.sdkKey)
        XCTAssertTrue(waitUntil { reloaded.calls("initialized").count == 2 })
        XCTAssertEqual(initializeCallbacks(reloaded), ["configLoaded", "initialized", "configLoaded", "initialized"])
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/sessions").count, 1)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/config/\(Self.sdkKey)").count, 1)
    }

    func testInitializingAgainBeforeTheConfigLoadedLeavesTheCallbacksToThatLoad() {
        Gleap.sharedInstance().initialized = 0
        GleapConsoleLogHelper.sharedInstance().consoleLogDisabled = true
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-1", gleapHash: "ghash-1"))
        GleapStubURLProtocol.stub("GET", "/config/\(Self.sdkKey)", .failure(.notConnectedToInternet))

        // The first config load fails, as in an offline start.
        Gleap.initialize(withProjectId: Self.sdkKey)
        XCTAssertNotNil(waitForRequest("/config/\(Self.sdkKey)"))
        spin(0.3)

        let reloaded = GleapDelegateSpy()
        Gleap.sharedInstance().delegate = reloaded
        Gleap.initialize(withProjectId: Self.sdkKey)
        spin(0.5)
        XCTAssertTrue(initializeCallbacks(reloaded).isEmpty, "there is no config to report yet")

        // When the config loads (the session recovery reloads it), the delegate set now hears about it once.
        load(["enableReplays": false], reload: true)
        XCTAssertTrue(waitUntil { reloaded.calls("initialized").count == 1 })
        spin(0.3)
        XCTAssertEqual(initializeCallbacks(reloaded), ["configLoaded", "initialized"])
        XCTAssertTrue(initializeCallbacks(spy).isEmpty)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/sessions").count, 1)
    }

    func testInitializingWithAnotherKeyStartsOver() {
        Gleap.sharedInstance().initialized = 0
        GleapConsoleLogHelper.sharedInstance().consoleLogDisabled = true
        GleapStubURLProtocol.stub("POST", "/sessions", Self.sessionReply(gleapId: "gid-1", gleapHash: "ghash-1"))
        stubConfig(["enableReplays": false])
        GleapStubURLProtocol.stub("GET", "/config/other-key", .json(["flowConfig": ["enableReplays": false], "projectActions": [String: Any]()]))

        Gleap.initialize(withProjectId: Self.sdkKey)
        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 1 })
        Gleap.initialize(withProjectId: "other-key")

        XCTAssertTrue(waitUntil { self.spy.calls("initialized").count == 2 })
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/sessions").count, 2)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: "/config/other-key").count, 1)
        XCTAssertEqual(spy.calls("configLoaded").count, 2)
    }

    /// Becoming active restarts the replays a second later; a config that turned them off in
    /// between wins.
    func testReplaysTurnedOffRightAfterTheAppBecameActiveStayOff() {
        let replays = GleapReplayHelper.sharedInstance()
        load(["enableReplays": true])
        XCTAssertTrue(replays.running)

        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        load(["enableReplays": false])
        spin(1.5)

        XCTAssertFalse(replays.running)
        XCTAssertFalse((replays.replayTimer as Timer?)?.isValid == true)
    }
}

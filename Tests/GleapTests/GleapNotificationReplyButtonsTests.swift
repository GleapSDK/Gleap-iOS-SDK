import XCTest
import ObjectiveC
@testable import Gleap

/// The reply buttons under a chat message's notification card: which buttons are drawn, what the
/// card shows of the message and of a sender without a picture, and the answer a reply or workflow
/// button sends (`POST /v3/shared/outbound-buttons/answer`). The class is internal to the SDK and
/// reached through the Objective-C runtime.
final class GleapNotificationReplyButtonsTests: GleapNetworkTestCase {
    private typealias SendAnswer = @convention(c) (AnyClass, Selector, NSString, NSString, @escaping @convention(block) () -> Void) -> Void
    private typealias SendAnswerWithTimeout = @convention(c) (AnyClass, Selector, NSString, NSString, Double, @escaping @convention(block) () -> Void) -> Void
    private typealias AnswerTimeout = @convention(c) (AnyClass, Selector) -> Double
    private typealias LineLimit = @convention(c) (AnyClass, Selector, Double) -> Int
    private typealias SameContact = @convention(c) (AnyClass, Selector, NSString?, NSString?) -> Bool

    private static let answerPath = "/v3/shared/outbound-buttons/answer"

    private func buttonsClass() throws -> AnyClass {
        try XCTUnwrap(NSClassFromString("GleapNotificationReplyButtons"), "GleapNotificationReplyButtons is missing")
    }

    private func classMethod(_ name: String) throws -> (AnyClass, Selector, IMP) {
        let cls = try buttonsClass()
        let selector = NSSelectorFromString(name)
        let method = try XCTUnwrap(class_getClassMethod(cls, selector), "+\(name) is missing")
        return (cls, selector, method_getImplementation(method))
    }

    private func call(_ name: String, _ argument: Any?) throws -> Any? {
        let (cls, selector, _) = try classMethod(name)
        return (cls as AnyObject).perform(selector, with: argument)?.takeUnretainedValue()
    }

    private func usableButtonIds(_ notification: Any?) throws -> [String] {
        let buttons = try XCTUnwrap(try call("usableButtonsFromNotification:", notification) as? [[String: Any]])
        return buttons.compactMap { $0["id"] as? String }
    }

    private func notification(buttons: Any?, shareToken: Any? = "share-1") -> [String: Any] {
        var data: [String: Any] = ["text": "Hi", "sender": ["name": "Ada"]]
        if let shareToken = shareToken {
            data["conversation"] = ["shareToken": shareToken]
        }
        if let buttons = buttons {
            data["buttons"] = buttons
        }
        return ["outbound": "out-1", "data": data]
    }

    // MARK: - How much of a long message a card shows

    func testALongMessageShowsWholeLinesThatFitTheFreeHeightBetweenTwoAndFifteen() throws {
        let (cls, selector, implementation) = try classMethod("messageLineLimitForAvailableHeight:")
        let lineLimit = unsafeBitCast(implementation, to: LineLimit.self)
        // One line is 19.6 points high.
        let cases: [(height: Double, lines: Int)] = [
            (1000, 15), (294, 15), (293, 14), (100, 5), (98, 5), (97, 4), (39.2, 2), (10, 2), (0, 2), (-50, 2),
        ]
        for testCase in cases {
            XCTAssertEqual(lineLimit(cls, selector, testCase.height), testCase.lines, "free height \(testCase.height)")
        }
    }

    // MARK: - What a news card shows under its title

    func testANewsCardShowsThePreviewTextTheServerSendsAsAString() throws {
        let data: [String: Any] = ["previewText": "  Add up to three buttons.\n"]
        XCTAssertEqual(try call("newsPreviewFromNotificationData:", data) as? String, "Add up to three buttons.")
    }

    func testANewsCardHasNoPreviewWithoutAUsableString() throws {
        let cases: [(name: String, data: Any?)] = [
            ("no data", nil),
            ("no field", [String: Any]()),
            ("null", ["previewText": NSNull()]),
            ("blank", ["previewText": "  \n "]),
            ("a number", ["previewText": 7]),
            ("an object", ["previewText": ["localized": ["en": "Hi"]]]),
            ("not a dictionary", "previewText"),
        ]
        for testCase in cases {
            XCTAssertEqual(try call("newsPreviewFromNotificationData:", testCase.data) as? String, "", testCase.name)
        }
    }

    // MARK: - Which buttons are drawn

    func testOnlyWellFormedButtonsWithAKnownActionAreDrawn() throws {
        let buttons: [Any] = [
            ["id": "b1", "label": "Yes", "action": "reply"],
            "not a dictionary",
            ["id": "", "label": "Empty id", "action": "reply"],
            ["id": 7, "label": "Number id", "action": "reply"],
            ["id": "b2", "label": "", "action": "reply"],
            ["id": "b3", "action": "reply"],
            ["id": "b4", "label": "Unknown", "action": "dance"],
            ["id": "b5", "label": "No action"],
            ["id": "b6", "label": "Workflow", "action": "workflow"],
            ["id": "b7", "label": "Close", "action": "close"],
        ]
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons)), ["b1", "b6", "b7"])
    }

    func testALinkButtonNeedsAnHttpUrl() throws {
        let buttons: [Any] = [
            ["id": "l1", "label": "Docs", "action": "link", "url": "https://gleap.io/docs"],
            ["id": "l2", "label": "Plain", "action": "link", "url": "http://example.com"],
            ["id": "l3", "label": "No url", "action": "link"],
            ["id": "l4", "label": "Empty", "action": "link", "url": ""],
            ["id": "l5", "label": "Script", "action": "link", "url": "javascript:alert(1)"],
            ["id": "l6", "label": "App", "action": "link", "url": "myapp://settings"],
            ["id": "l7", "label": "Number", "action": "link", "url": 42],
        ]
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons)), ["l1", "l2"])
    }

    func testReplyAndWorkflowButtonsNeedTheConversation() throws {
        let buttons: [Any] = [
            ["id": "r", "label": "Reply", "action": "reply"],
            ["id": "w", "label": "Workflow", "action": "workflow"],
            ["id": "c", "label": "Close", "action": "close"],
            ["id": "l", "label": "Link", "action": "link", "url": "https://gleap.io"],
        ]
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons, shareToken: nil)), ["c", "l"])
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons, shareToken: "")), ["c", "l"])
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons, shareToken: 12)), ["c", "l"])
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons, shareToken: "share-1")), ["r", "w", "c"])
    }

    func testNoMoreThanThreeButtonsAreDrawn() throws {
        let buttons: [Any] = (1...5).map { ["id": "b\($0)", "label": "Option \($0)", "action": "reply"] }
        XCTAssertEqual(try usableButtonIds(notification(buttons: buttons)), ["b1", "b2", "b3"])
    }

    func testANotificationWithoutButtonsDrawsNone() throws {
        XCTAssertEqual(try usableButtonIds(notification(buttons: nil)), [])
        XCTAssertEqual(try usableButtonIds(notification(buttons: "reply")), [])
        XCTAssertEqual(try usableButtonIds(notification(buttons: ["id": "b1", "label": "Yes", "action": "reply"])), [])
        XCTAssertEqual(try usableButtonIds(["outbound": "out-1", "data": "text"]), [])
        XCTAssertEqual(try usableButtonIds(["outbound": "out-1"]), [])
        XCTAssertEqual(try usableButtonIds(nil), [])
    }

    // MARK: - What the card shows

    func testTheCardShowsTheFullTextWhenTheServerSendsIt() throws {
        let cases: [([String: Any]?, String)] = [
            (["text": "Short preview…", "fullText": "The whole message.\nSecond paragraph."], "The whole message.\nSecond paragraph."),
            (["text": "Short preview…", "fullText": ""], "Short preview…"),
            (["text": "Short preview…", "fullText": 3], "Short preview…"),
            (["text": "Short preview…"], "Short preview…"),
            (["fullText": "Only the full text"], "Only the full text"),
            (["text": 5], ""),
            ([:], ""),
            (nil, ""),
        ]
        for (data, expected) in cases {
            XCTAssertEqual(try call("cardTextFromNotificationData:", data) as? String, expected, "for \(String(describing: data))")
        }
    }

    func testASenderWithoutAPictureShowsUpToTwoInitials() throws {
        let cases: [(String?, String)] = [
            ("Ada Lovelace", "AL"),
            ("ada", "A"),
            ("  jürgen   müller schmidt ", "JM"),
            ("Grace Brewster Hopper", "GB"),
            ("(Bob) Smith", "BS"),
            ("", ""),
            ("   ", ""),
            (nil, ""),
        ]
        for (name, expected) in cases {
            XCTAssertEqual(try call("initialsFromName:", name) as? String, expected, "for \(String(describing: name))")
        }
    }

    // MARK: - The answer

    private func sendAnswer(shareToken: String, buttonId: String, calls: GleapBox<Int>) throws {
        let (cls, selector, imp) = try classMethod("sendAnswerWithShareToken:buttonId:completion:")
        unsafeBitCast(imp, to: SendAnswer.self)(cls, selector, shareToken as NSString, buttonId as NSString) {
            XCTAssertTrue(Thread.isMainThread, "the completion runs on the main queue")
            calls.value = (calls.value ?? 0) + 1
        }
    }

    func testAnAnswerThatReturnsAfterALogoutIsNotThisContactsAnyMore() throws {
        let (cls, selector, implementation) = try classMethod("isAnswerSentAs:stillForContact:")
        let sameContact = unsafeBitCast(implementation, to: SameContact.self)

        XCTAssertTrue(sameContact(cls, selector, "gid-1", "gid-1"), "the same contact")
        XCTAssertTrue(sameContact(cls, selector, nil, nil), "no session before and after")
        XCTAssertFalse(sameContact(cls, selector, "gid-1", nil), "logged out meanwhile")
        XCTAssertFalse(sameContact(cls, selector, "gid-1", "gid-2"), "another contact signed in meanwhile")
        XCTAssertFalse(sameContact(cls, selector, nil, "gid-2"), "a session started meanwhile")
    }

    func testTheAnswerTimesOutAfterEightSeconds() throws {
        let (cls, selector, imp) = try classMethod("answerTimeout")
        XCTAssertEqual(unsafeBitCast(imp, to: AnswerTimeout.self)(cls, selector), 8.0)
    }

    func testAnAnswerPostsTheButtonForTheConversationAndCompletesOnce() throws {
        installSession(gleapId: "gid-1", gleapHash: "ghash-1")
        GleapStubURLProtocol.stub("POST", Self.answerPath, .json(["success": true]))
        let calls = GleapBox<Int>()

        try sendAnswer(shareToken: "share-1", buttonId: "b1", calls: calls)

        let request = try XCTUnwrap(waitForRequest(Self.answerPath))
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.url.host, "api.gleap.test")
        XCTAssertEqual(request.json?["ticketShareToken"] as? String, "share-1")
        XCTAssertEqual(request.json?["buttonId"] as? String, "b1")
        XCTAssertEqual(request.json?.count, 2)
        XCTAssertEqual(request.header("Content-Type"), "application/json")
        XCTAssertEqual(request.header("Api-Token"), Self.sdkKey)
        XCTAssertEqual(request.header("Gleap-Id"), "gid-1")
        XCTAssertEqual(request.header("Gleap-Hash"), "ghash-1")

        XCTAssertTrue(waitUntil { calls.value == 1 })
        spin(0.5)
        XCTAssertEqual(calls.value, 1)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: Self.answerPath).count, 1, "no retry")
    }

    func testARefusedAnswerStillCompletesOnce() throws {
        installSession()
        GleapStubURLProtocol.stub("POST", Self.answerPath, .json(["message": "nope"], status: 500))
        let calls = GleapBox<Int>()

        try sendAnswer(shareToken: "share-1", buttonId: "b1", calls: calls)

        XCTAssertTrue(waitUntil { calls.value == 1 })
        spin(0.5)
        XCTAssertEqual(calls.value, 1)
        XCTAssertEqual(GleapStubURLProtocol.requests(path: Self.answerPath).count, 1, "no retry")
    }

    func testAnAnswerWithoutNetworkStillCompletesOnce() throws {
        installSession()
        GleapStubURLProtocol.stub("POST", Self.answerPath, .failure(.notConnectedToInternet))
        let calls = GleapBox<Int>()

        try sendAnswer(shareToken: "share-1", buttonId: "b1", calls: calls)

        XCTAssertTrue(waitUntil { calls.value == 1 })
        spin(0.5)
        XCTAssertEqual(calls.value, 1)
    }

    func testAnAnswerThatTakesTooLongCompletesOnceAtTheTimeout() throws {
        installSession()
        // The stub holds the answer back, on the loading thread, until the test lets it go.
        let letAnswerGo = DispatchSemaphore(value: 0)
        defer { letAnswerGo.signal() }
        GleapStubURLProtocol.stub("POST", Self.answerPath) { _ in
            letAnswerGo.wait()
            return .json(["success": true])
        }
        let calls = GleapBox<Int>()
        let callsWhileHeld = GleapBox<Int>()
        let (cls, selector, imp) = try classMethod("sendAnswerWithShareToken:buttonId:timeout:completion:")

        unsafeBitCast(imp, to: SendAnswerWithTimeout.self)(cls, selector, "share-1", "b1", 0.3) {
            calls.value = (calls.value ?? 0) + 1
        }
        // Read by a later timer of the same queue, not by the clock: a stalled main thread runs both late, in this order.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { callsWhileHeld.value = calls.value ?? 0 }

        XCTAssertTrue(waitUntil { callsWhileHeld.value != nil })
        XCTAssertEqual(callsWhileHeld.value, 1, "completed at the timeout, while the answer was still held back")

        letAnswerGo.signal()
        XCTAssertTrue(try waitUntilAnswerRequestsEnded())
        XCTAssertEqual(calls.value, 1, "the late answer does not complete a second time")
    }

    /// Waits until the SDK's API session has no answer request left, so each has run its completion handler.
    private func waitUntilAnswerRequestsEnded() throws -> Bool {
        let client: AnyClass = try XCTUnwrap(NSClassFromString("GleapAPIClient"), "GleapAPIClient is missing")
        let selector = NSSelectorFromString("apiSession")
        _ = try XCTUnwrap(class_getClassMethod(client, selector), "+apiSession is missing")
        let session = try XCTUnwrap((client as AnyObject).perform(selector)?.takeUnretainedValue() as? URLSession)
        let ended = GleapBox<Bool>()
        return waitUntil {
            session.getAllTasks { tasks in
                ended.value = !tasks.contains { $0.originalRequest?.url?.path == Self.answerPath }
            }
            return ended.value == true
        }
    }
}

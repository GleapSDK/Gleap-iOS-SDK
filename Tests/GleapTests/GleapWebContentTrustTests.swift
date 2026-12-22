import XCTest
import ObjectiveC
import WebKit
@testable import Gleap

private final class ApplicationStandIn: NSObject {
    private(set) var opened: [String] = []

    @objc(openURL:options:completionHandler:)
    func open(_ url: NSURL, options: NSDictionary?, completionHandler: AnyObject?) {
        opened.append(url.absoluteString ?? "")
    }

    @objc(canOpenURL:)
    func canOpen(_ url: NSURL) -> Bool { true }
}

/// Which web content may use the native bridge, the camera and the microphone. The rules live in
/// an internal class, so they are reached through the Objective-C runtime.
final class GleapWebContentTrustTests: XCTestCase {
    private typealias AcceptsMessage = @convention(c) (AnyClass, Selector, Bool, NSString?, NSString?) -> Bool
    private typealias MediaCaptureDecision = @convention(c) (AnyClass, Selector, NSString?, NSString?) -> Int
    private typealias MakeConfiguration = @convention(c) (AnyClass, Selector, AnyObject, NSString, Bool) -> WKWebViewConfiguration

    private func webViewSupport() throws -> AnyClass {
        try XCTUnwrap(NSClassFromString("GleapWebViewSupport"))
    }

    private func acceptsMessage() throws -> (Bool, String?, String?) -> Bool {
        let support: AnyClass = try webViewSupport()
        let selector = NSSelectorFromString("acceptsMessageFromMainFrame:host:forPageURL:")
        let method = try XCTUnwrap(class_getClassMethod(support, selector))
        let function = unsafeBitCast(method_getImplementation(method), to: AcceptsMessage.self)
        return { isMainFrame, host, pageURL in function(support, selector, isMainFrame, host as NSString?, pageURL as NSString?) }
    }

    func testOnlyTheMainFrameOfTheConfiguredHostMayUseTheBridge() throws {
        let accepts = try acceptsMessage()
        let frameUrl = "https://messenger-app.gleap.io/appnew"

        XCTAssertTrue(accepts(true, "messenger-app.gleap.io", frameUrl))
        XCTAssertTrue(accepts(true, "Messenger-App.Gleap.io", frameUrl), "hosts compare case-insensitively")
        XCTAssertFalse(accepts(false, "messenger-app.gleap.io", frameUrl), "a subframe, even on the same host")
        XCTAssertFalse(accepts(true, "www.youtube.com", frameUrl), "embedded third-party content")
        XCTAssertFalse(accepts(true, "messenger-app.gleap.io.example.com", frameUrl))
        XCTAssertFalse(accepts(true, "gleap.io", frameUrl))
        XCTAssertFalse(accepts(true, nil, frameUrl), "no origin (about:blank, data:)")
        XCTAssertFalse(accepts(true, "", frameUrl))
        XCTAssertFalse(accepts(true, "messenger-app.gleap.io", nil))
        XCTAssertFalse(accepts(true, "messenger-app.gleap.io", "not a url"))
        XCTAssertTrue(accepts(true, "outboundmedia.gleap.io", "https://outboundmedia.gleap.io/modal"))
        XCTAssertTrue(accepts(true, "localhost", "http://localhost:8765/frame"), "custom URLs work the same way")
    }

    func testOnlyTheBannersOwnPageGetsCameraAndMicrophoneWithoutAsking() throws {
        let support: AnyClass = try webViewSupport()
        let selector = NSSelectorFromString("mediaCaptureDecisionForHost:pageURL:")
        let method = try XCTUnwrap(class_getClassMethod(support, selector))
        let function = unsafeBitCast(method_getImplementation(method), to: MediaCaptureDecision.self)
        let decision = { (host: String?) in WKPermissionDecision(rawValue: function(support, selector, host as NSString?, "https://outboundmedia.gleap.io" as NSString)) }

        XCTAssertEqual(decision("outboundmedia.gleap.io"), .grant)
        XCTAssertEqual(decision("OutboundMedia.gleap.io"), .grant)
        XCTAssertEqual(decision("www.youtube.com"), .prompt)
        XCTAssertEqual(decision("outboundmedia.gleap.io.example.com"), .prompt)
        XCTAssertEqual(decision(nil), .prompt)
    }

    /// The web views share one private store while the app runs (a survey reopened in the same
    /// session keeps its answers), but never across Gleap users.
    func testWebViewsShareTheirStoreUntilTheGleapUserChanges() throws {
        let support: AnyClass = try webViewSupport()
        let selector = NSSelectorFromString("configurationWithMessageHandler:name:allowsInlineMediaPlayback:")
        let method = try XCTUnwrap(class_getClassMethod(support, selector))
        let function = unsafeBitCast(method_getImplementation(method), to: MakeConfiguration.self)
        final class Handler: NSObject, WKScriptMessageHandler {
            func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {}
        }
        let handler = Handler()
        let store = { function(support, selector, handler, "gleapCallback", false).websiteDataStore }

        let sessions = GleapSessionHelper.sharedInstance()
        let previous = sessions.currentSession
        defer { sessions.currentSession = previous }
        let session = { (gleapId: String) -> GleapSession in
            let session = GleapSession()
            session.gleapId = gleapId
            session.gleapHash = "hash-" + gleapId
            return session
        }

        sessions.currentSession = session("user-a")
        let first = store()
        XCTAssertFalse(first.isPersistent)
        XCTAssertTrue(first === store(), "one store for every web view")

        sessions.currentSession = session("user-a")
        XCTAssertTrue(first === store(), "the same user refreshed keeps it")

        sessions.currentSession = session("user-b")
        let second = store()
        XCTAssertFalse(first === second, "another user gets a new store")
        XCTAssertFalse(second.isPersistent)

        sessions.currentSession = nil
        XCTAssertFalse(second === store(), "a cleared identity gets a new store")
    }

    func testFullOriginChecksRejectSchemeDowngradeAndPortMismatch() throws {
        typealias AcceptsOrigin = @convention(c) (AnyClass, Selector, Bool, NSString?, NSString?, Int, NSString?) -> Bool
        typealias MediaOrigin = @convention(c) (AnyClass, Selector, NSString?, NSString?, Int, NSString?) -> Int

        let support: AnyClass = try webViewSupport()
        let acceptSel = NSSelectorFromString("acceptsMessageFromMainFrame:protocol:host:port:forPageURL:")
        let acceptMethod = try XCTUnwrap(class_getClassMethod(support, acceptSel))
        let acceptFn = unsafeBitCast(method_getImplementation(acceptMethod), to: AcceptsOrigin.self)

        let mediaSel = NSSelectorFromString("mediaCaptureDecisionForProtocol:host:port:pageURL:")
        let mediaMethod = try XCTUnwrap(class_getClassMethod(support, mediaSel))
        let mediaFn = unsafeBitCast(method_getImplementation(mediaMethod), to: MediaOrigin.self)

        let frameUrl = "https://messenger-app.gleap.io/appnew" as NSString
        XCTAssertTrue(acceptFn(support, acceptSel, true, "https", "messenger-app.gleap.io", 0, frameUrl))
        XCTAssertTrue(acceptFn(support, acceptSel, true, "https", "messenger-app.gleap.io", 443, frameUrl))
        XCTAssertFalse(acceptFn(support, acceptSel, true, "http", "messenger-app.gleap.io", 80, frameUrl), "scheme downgrade rejected")
        XCTAssertFalse(acceptFn(support, acceptSel, true, "https", "messenger-app.gleap.io", 8443, frameUrl), "port mismatch rejected")
        XCTAssertFalse(acceptFn(support, acceptSel, false, "https", "messenger-app.gleap.io", 443, frameUrl), "subframe rejected")

        let localUrl = "http://localhost:8765/frame" as NSString
        XCTAssertTrue(acceptFn(support, acceptSel, true, "http", "localhost", 8765, localUrl))
        XCTAssertFalse(acceptFn(support, acceptSel, true, "http", "localhost", 8766, localUrl))

        XCTAssertEqual(WKPermissionDecision(rawValue: mediaFn(support, mediaSel, "https", "messenger-app.gleap.io", 443, frameUrl)), .grant)
        XCTAssertEqual(WKPermissionDecision(rawValue: mediaFn(support, mediaSel, "http", "messenger-app.gleap.io", 80, frameUrl)), .prompt)
        XCTAssertEqual(WKPermissionDecision(rawValue: mediaFn(support, mediaSel, "https", "messenger-app.gleap.io", 8443, frameUrl)), .prompt)
    }

    /// `window.open` needs no tap and works from embedded third-party content, so it must not reach
    /// other apps or the app's own deep links.
    func testAPageThatOpensAWindowOnlyReachesWebPages() throws {
        typealias Present = @convention(c) (AnyClass, Selector, NSURL?, UIViewController?) -> Void
        let support: AnyClass = try webViewSupport()
        let selector = NSSelectorFromString("presentURLInSafari:from:")
        let method = try XCTUnwrap(class_getClassMethod(support, selector))
        let present = unsafeBitCast(method_getImplementation(method), to: Present.self)

        // The test process runs without an app object: a stand-in records what would leave the app.
        let application = ApplicationStandIn()
        let provide: @convention(block) (AnyObject) -> AnyObject = { _ in application }
        let shared = try XCTUnwrap(class_getClassMethod(UIApplication.self, NSSelectorFromString("sharedApplication")))
        let original = method_setImplementation(shared, imp_implementationWithBlock(provide))
        defer { method_setImplementation(shared, original) }

        for url in ["hostapp://account/delete", "tel:123", "sms:123", "file:///etc/hosts", "javascript:alert(1)"] {
            present(support, selector, NSURL(string: url), nil)
            present(support, selector, NSURL(string: url), UIViewController())
        }
        XCTAssertEqual(application.opened, [])

        present(support, selector, NSURL(string: "https://www.gleap.io"), nil)
        XCTAssertEqual(application.opened, ["https://www.gleap.io"], "a web page still opens")
    }

    /// A custom frame, banner or modal URL written with `http` whose server redirects to `https`.
    func testAPageThatMovedToHTTPSOnTheSameHostStaysTrusted() throws {
        typealias AcceptsOrigin = @convention(c) (AnyClass, Selector, Bool, NSString?, NSString?, Int, NSString?) -> Bool
        typealias SameOrigin = @convention(c) (AnyClass, Selector, NSURL?, NSString?) -> Bool
        let support: AnyClass = try webViewSupport()
        let acceptSelector = NSSelectorFromString("acceptsMessageFromMainFrame:protocol:host:port:forPageURL:")
        let acceptMethod = try XCTUnwrap(class_getClassMethod(support, acceptSelector))
        let accepts = unsafeBitCast(method_getImplementation(acceptMethod), to: AcceptsOrigin.self)
        let sameSelector = NSSelectorFromString("isURL:sameOriginAsPageURL:")
        let sameMethod = try XCTUnwrap(class_getClassMethod(support, sameSelector))
        let same = unsafeBitCast(method_getImplementation(sameMethod), to: SameOrigin.self)

        let page = "http://support.example.com/widget" as NSString
        XCTAssertTrue(accepts(support, acceptSelector, true, "https", "support.example.com", 0, page))
        XCTAssertTrue(same(support, sameSelector, NSURL(string: "https://support.example.com/widget"), page))

        XCTAssertFalse(accepts(support, acceptSelector, true, "https", "example.com", 0, page), "another host")
        XCTAssertFalse(accepts(support, acceptSelector, true, "https", "support.example.com", 8443, page), "another port")
        XCTAssertFalse(same(support, sameSelector, NSURL(string: "https://support.example.com:8443/widget"), page))
        XCTAssertFalse(same(support, sameSelector, NSURL(string: "http://support.example.com/"), "https://support.example.com/"), "a downgrade")
        XCTAssertFalse(accepts(support, acceptSelector, true, "https", "localhost", 0, "http://localhost:8765/frame"), "a configured port is exact")
    }

    /// A banner or modal button without further settings sends no data object.
    func testAButtonWithoutDataStillOpensAConversation() throws {
        typealias Perform = @convention(c) (AnyClass, Selector, NSString, AnyObject?) -> Void
        let actions: AnyClass = try XCTUnwrap(NSClassFromString("GleapOutboundActions"))
        let selector = NSSelectorFromString("performAction:data:")
        let method = try XCTUnwrap(class_getClassMethod(actions, selector))
        let perform = unsafeBitCast(method_getImplementation(method), to: Perform.self)

        var bots: [String?] = []
        let recorder: @convention(block) (AnyObject, NSString?, Bool) -> Void = { _, botId, _ in bots.append(botId as String?) }
        let startBot = try XCTUnwrap(class_getClassMethod(Gleap.self, NSSelectorFromString("startBot:showBackButton:")))
        let original = method_setImplementation(startBot, imp_implementationWithBlock(recorder))
        defer { method_setImplementation(startBot, original) }

        perform(actions, selector, "start-conversation", nil)
        perform(actions, selector, "start-conversation", NSNull())
        perform(actions, selector, "start-conversation", ["botId": "bot-1"] as NSDictionary)
        XCTAssertEqual(bots, [nil, nil, "bot-1"])

        // An article needs its id: without one there is nothing to open, and nothing may crash.
        perform(actions, selector, "show-news-article", nil)
        perform(actions, selector, "show-news-article", "text" as NSString)
    }
}

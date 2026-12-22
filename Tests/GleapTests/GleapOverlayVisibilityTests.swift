import WebKit
import XCTest
@testable import Gleap

/// What Gleap shows in the app's own window (chat button, banner, modal, message cards) and when: nothing while its
/// widget is open, so nothing of it is in a screenshot or recording an agent asked for either.
final class GleapOverlayVisibilityTests: XCTestCase {
    private var previousConfig: Any?
    private var previousBannerUrl = ""
    private var overlay = GleapUIOverlayViewController()
    private let screen = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))

    override func setUp() {
        super.setUp()
        // Via KVC to keep a nil config nil (the property is nonnull in Swift).
        previousConfig = GleapConfigHelper.sharedInstance().value(forKey: "config")
        previousBannerUrl = Gleap.sharedInstance().bannerUrl
        Gleap.setBannerUrl("https://banner.invalid")
        overlay = GleapUIOverlayViewController()
        overlay.feedbackButton = GleapFeedbackButton(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
    }

    override func tearDown() {
        overlay.feedbackButton?.removeFromSuperview()
        overlay.banner?.removeFromSuperview()
        GleapWidgetManager.sharedInstance().widgetOpened = false
        Gleap.setBannerUrl(previousBannerUrl)
        GleapConfigHelper.sharedInstance().setValue(previousConfig, forKey: "config")
        super.tearDown()
    }

    func testABannerThatIsReadyWhileTheWidgetIsOpenShowsOnlyAfterItCloses() throws {
        let banner = addBanner()
        GleapWidgetManager.sharedInstance().widgetOpened = true
        overlay.updateUI()

        try finishLoading(banner)
        XCTAssertEqual(banner.alpha, 0, "the widget is open")

        GleapWidgetManager.sharedInstance().widgetOpened = false
        overlay.updateUI()
        XCTAssertEqual(banner.alpha, 1, "the widget is closed again")
    }

    func testABannerShowsOnceItsPageIsReady() throws {
        let banner = addBanner()
        // Runs for every change of the config or the session, also while the banner still loads.
        overlay.updateUI()
        XCTAssertEqual(banner.alpha, 0, "its page is still loading")

        try finishLoading(banner)
        XCTAssertEqual(banner.alpha, 1)
    }

    func testEverythingHidesWhileTheWidgetIsOpen() {
        let modal = GleapModal(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        overlay.modal = modal
        for opened in [false, true, false] {
            GleapWidgetManager.sharedInstance().widgetOpened = opened
            overlay.updateUI()
            XCTAssertEqual(modal.alpha, opened ? 0 : 1, "modal, widget open: \(opened)")
            XCTAssertEqual(overlay.feedbackButton?.alpha, opened ? 0 : 1, "chat button, widget open: \(opened)")
        }
    }

    func testAModalThatFadesOutDoesNotComeBack() {
        let modal = GleapModal(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        modal.uiOverlayViewController = overlay
        overlay.modal = modal
        overlay.updateUI()
        XCTAssertEqual(modal.alpha, 1)

        modal.perform(NSSelectorFromString("hideModal"))
        overlay.updateUI()
        XCTAssertEqual(modal.alpha, 0, "a refresh while it fades out")
    }

    func testTheClassicTabStaysAwayWhileMessageCardsAreShown() {
        for (position, alphaWithCards) in [("BUTTON_CLASSIC", 0), ("BUTTON_CLASSIC_LEFT", 0), ("BUTTON_CLASSIC_BOTTOM", 0), ("BOTTOM_RIGHT", 1)] {
            GleapConfigHelper.sharedInstance().config = ["feedbackButtonPosition": position, "buttonLogo": "file:///no-logo"]
            overlay.setNotifications([["outbound": "out-1"]])
            XCTAssertEqual(overlay.feedbackButton?.alpha, CGFloat(alphaWithCards), "\(position) with a card")
            overlay.updateUI()
            XCTAssertEqual(overlay.feedbackButton?.alpha, CGFloat(alphaWithCards), "\(position) with a card, after a refresh")
            overlay.setNotifications([])
            XCTAssertEqual(overlay.feedbackButton?.alpha, 1, "\(position) without cards")
        }
    }

    private func addBanner() -> GleapBanner {
        let banner = GleapBanner(frame: CGRect(x: 0, y: 0, width: 300, height: 70))
        banner.uiOverlayViewController = overlay
        overlay.banner = banner
        screen.addSubview(banner)
        banner.setup(withData: ["format": "floating"])
        return banner
    }

    // The banner's page answers that it has its data, as the real one does once it is drawn.
    private func finishLoading(_ banner: GleapBanner) throws {
        banner.webView.loadHTMLString(
            "<script>window.webkit.messageHandlers.gleapBannerCallback.postMessage({name: 'banner-data-set'})</script>",
            baseURL: URL(string: Gleap.sharedInstance().bannerUrl)
        )
        let shown = expectation(for: NSPredicate(format: "shown == YES"), evaluatedWith: banner)
        wait(for: [shown], timeout: 20)
    }
}

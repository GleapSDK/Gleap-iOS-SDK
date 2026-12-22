import ObjectiveC
import UIKit
import XCTest
@testable import Gleap

/// The chat button lives in the app's own window: screenshots for reports show the app without it, and a screen
/// reader finds it as a button with a name.
final class GleapFeedbackButtonTests: XCTestCase {
    private typealias RemoveButton = @convention(c) (AnyClass, Selector, UIImage, UIWindow) -> UIImage

    private var previousConfig: Any?

    override func setUp() {
        super.setUp()
        // Via KVC to keep a nil config nil (the property is nonnull in Swift).
        previousConfig = GleapConfigHelper.sharedInstance().value(forKey: "config")
    }

    override func tearDown() {
        GleapConfigHelper.sharedInstance().setValue(previousConfig, forKey: "config")
        super.tearDown()
    }

    func testAReportScreenshotShowsTheAppWithoutTheChatButton() throws {
        // Taking the picture needs an active app, which the test host is not: the layers stand in for it here.
        let renderer: AnyClass = try XCTUnwrap(NSClassFromString("GleapCaptureRenderer"))
        let selector = NSSelectorFromString("screenshot:withoutFeedbackButtonOfWindow:")
        let method = try XCTUnwrap(class_getClassMethod(renderer, selector), "\(selector) is missing")
        let removeButton = unsafeBitCast(method_getImplementation(method), to: RemoveButton.self)

        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            .map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
        let screen = UIViewController()
        screen.view.backgroundColor = .blue
        window.rootViewController = screen
        window.makeKeyAndVisible()
        let button = GleapFeedbackButton(frame: CGRect(x: 40, y: 200, width: 56, height: 56))
        button.backgroundColor = .red
        button.isHidden = false
        // The app's own view in the same window stays in the picture.
        let appView = UIView(frame: CGRect(x: 40, y: 400, width: 56, height: 56))
        appView.backgroundColor = .green
        window.addSubview(appView)
        window.addSubview(button)
        defer {
            button.removeFromSuperview()
            window.rootViewController = nil
            window.isHidden = true
        }

        window.layoutIfNeeded()
        let picture = UIGraphicsImageRenderer(size: window.bounds.size).image { window.layer.render(in: $0.cgContext) }
        XCTAssertEqual(color(in: picture, at: button.center), [255, 0, 0], "the picture has the button")

        let screenshot = removeButton(renderer, selector, picture, window)
        XCTAssertEqual(color(in: screenshot, at: appView.center), [0, 255, 0], "the app's view next to the button")
        XCTAssertEqual(color(in: screenshot, at: button.center), [0, 0, 255], "the app's screen behind the button")
        XCTAssertEqual([screenshot.size.width, screenshot.size.height, screenshot.scale], [picture.size.width, picture.size.height, picture.scale])
        XCTAssertFalse(button.isHidden, "the user still sees the button")
    }

    /// The spot of the button is drawn again from the views below it: what is masked there stays black.
    func testAMaskedViewBehindTheChatButtonStaysMasked() throws {
        let renderer: AnyClass = try XCTUnwrap(NSClassFromString("GleapCaptureRenderer"))
        let selector = NSSelectorFromString("screenshot:withoutFeedbackButtonOfWindow:")
        let method = try XCTUnwrap(class_getClassMethod(renderer, selector), "\(selector) is missing")
        let removeButton = unsafeBitCast(method_getImplementation(method), to: RemoveButton.self)

        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            .map { UIWindow(windowScene: $0) } ?? UIWindow(frame: UIScreen.main.bounds)
        window.backgroundColor = .blue
        window.isHidden = false
        let secret = UIView(frame: CGRect(x: 40, y: 200, width: 30, height: 56))
        secret.backgroundColor = .green
        let button = GleapFeedbackButton(frame: CGRect(x: 40, y: 200, width: 56, height: 56))
        button.isHidden = false
        window.addSubview(secret)
        window.addSubview(button)
        Gleap.maskView(secret)
        defer {
            Gleap.unmaskView(secret)
            button.removeFromSuperview()
            window.isHidden = true
        }

        let picture = UIGraphicsImageRenderer(size: window.bounds.size).image { window.layer.render(in: $0.cgContext) }
        let screenshot = removeButton(renderer, selector, picture, window)
        XCTAssertEqual(color(in: screenshot, at: secret.center), [0, 0, 0], "the masked view behind the button")
        XCTAssertEqual(color(in: screenshot, at: CGPoint(x: 85, y: 228)), [0, 0, 255], "the app's screen next to it")
    }

    func testAScreenReaderFindsTheChatButtonByName() {
        // (the project's button text, what the button is called)
        let cases: [(text: Any?, name: String)] = [
            ("Help & feedback", "Help & feedback"), ("  ", "Open support chat"), (nil, "Open support chat"), (7, "Open support chat"),
        ]
        for position in ["BOTTOM_RIGHT", "BUTTON_CLASSIC"] {
            for (text, name) in cases {
                var config: [String: Any] = ["feedbackButtonPosition": position, "buttonLogo": "file:///no-logo"]
                config["widgetButtonText"] = text
                GleapConfigHelper.sharedInstance().config = config
                let button = GleapFeedbackButton(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
                button.applyConfig()

                XCTAssertTrue(button.isAccessibilityElement)
                XCTAssertTrue(button.accessibilityTraits.contains(.button))
                XCTAssertEqual(button.accessibilityLabel, name, "\(position), text \(String(describing: text))")
            }
        }

        let button = GleapFeedbackButton(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
        XCTAssertNil(button.accessibilityValue)
        button.setNotificationCount(12)
        XCTAssertEqual(button.accessibilityValue, "9+", "the unread badge is read with the button")
        button.setNotificationCount(0)
        XCTAssertNil(button.accessibilityValue)
    }

    // Red, green and blue (0 to 255, saturated to the pure colors above) of a point of the screenshot.
    private func color(in image: UIImage?, at point: CGPoint) -> [Int]? {
        guard let scale = image?.scale, let image = image?.cgImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let origin = CGPoint(x: -point.x * scale, y: point.y * scale - CGFloat(image.height) + 1)
        context.draw(image, in: CGRect(origin: origin, size: CGSize(width: image.width, height: image.height)))
        return pixel[0..<3].map { $0 > 127 ? 255 : 0 }
    }

    /// A color the SDK cannot read must not make the button or the header invisible.
    func testAColorThatCannotBeReadIsBlackAndNotInvisible() {
        for value in ["rgb(12, 34, 56)", "transparent", "#"] {
            XCTAssertEqual(GleapUIHelper.color(fromHexString: value), UIColor(red: 0, green: 0, blue: 0, alpha: 1), value)
        }
        XCTAssertEqual(GleapUIHelper.color(fromHexString: "#485BFF"), UIColor(red: 72 / 255, green: 91 / 255, blue: 1, alpha: 1))
    }
}

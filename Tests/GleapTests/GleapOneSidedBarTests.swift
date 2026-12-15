import XCTest
import ObjectiveC
import UIKit
@testable import Gleap

/// Where the launcher keeps out of the screen's edge: a bar on one side of the screen (a
/// foldable's status column) insets that side only, while a notch in landscape insets both sides
/// alike. The class is internal to the SDK and reached through the Objective-C runtime.
final class GleapOneSidedBarTests: XCTestCase {
    private typealias IsOnOneSide = @convention(c) (AnyClass, Selector, UIEdgeInsets) -> Bool

    func testOnlyAnInsetOnOneSideOfTheScreenCountsAsABar() throws {
        let cls: AnyClass = try XCTUnwrap(NSClassFromString("GleapOneSidedBar"), "GleapOneSidedBar is missing")
        let selector = NSSelectorFromString("isOnOneSideOnlyWithInsets:")
        let method = try XCTUnwrap(class_getClassMethod(cls, selector), "+isOnOneSideOnlyWithInsets: is missing")
        let isOnOneSide = unsafeBitCast(method_getImplementation(method), to: IsOnOneSide.self)

        let cases: [(left: CGFloat, right: CGFloat, bar: Bool)] = [
            (0, 84, true), (84, 0, true), (20, 84, true),
            (0, 0, false), (59, 59, false), (47, 47.3, false), (0, 0.4, false),
        ]
        for testCase in cases {
            let insets = UIEdgeInsets(top: 54, left: testCase.left, bottom: 34, right: testCase.right)
            XCTAssertEqual(isOnOneSide(cls, selector, insets), testCase.bar, "left \(testCase.left), right \(testCase.right)")
        }
    }
}

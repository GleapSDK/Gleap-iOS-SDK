import ObjectiveC
import XCTest
@testable import Gleap

/// What environment data leaves the device: ignored props stay out, disk space only in reports the user sends.
final class GleapMetaDataPrivacyTests: XCTestCase {
    private typealias GetMetaDataWithDisk = @convention(c) (AnyObject, Selector, Bool) -> NSDictionary

    override func setUp() {
        super.setUp()
        Gleap.setEnvDataPropsToIgnore([])
        Gleap.setDisableEnvData(false)
    }

    override func tearDown() {
        Gleap.setEnvDataPropsToIgnore([])
        Gleap.setDisableEnvData(false)
        super.tearDown()
    }

    func testMetaDataIncludesTelemetryAndRespectsEnvDataPropsToIgnore() {
        Gleap.setEnvDataPropsToIgnore(["totalRAM", "cpuUsage", "timezone"])
        let metaData = GleapMetaDataHelper.sharedInstance().getMetaData()

        XCTAssertNil(metaData["totalRAM"])
        XCTAssertNil(metaData["cpuUsage"])
        XCTAssertNil(metaData["timezone"])
        XCTAssertNotNil(metaData["cpuCores"])
        XCTAssertNotNil(metaData["thermalState"])
    }

    func testDiskSpaceIsOmittedForNonInteractiveReports() throws {
        let helper = GleapMetaDataHelper.sharedInstance()
        let selector = NSSelectorFromString("getMetaDataIncludingDiskSpace:")
        let method = try XCTUnwrap(class_getInstanceMethod(GleapMetaDataHelper.self, selector))
        let fn = unsafeBitCast(method_getImplementation(method), to: GetMetaDataWithDisk.self)

        let withoutDisk = fn(helper, selector, false) as? [String: Any] ?? [:]
        XCTAssertNil(withoutDisk["totalDiskSpace"])
        XCTAssertNil(withoutDisk["totalFreeDiskSpace"])

        let withDisk = fn(helper, selector, true) as? [String: Any] ?? [:]
        XCTAssertNotNil(withDisk["totalDiskSpace"])
        XCTAssertNotNil(withDisk["totalFreeDiskSpace"])

        let silentFeedback = GleapFeedback()
        silentFeedback.appendData(["isSilent": true])
        silentFeedback.prepareMainThreadData()
        let silentMeta = silentFeedback.data["metaData"] as? [String: Any] ?? [:]
        XCTAssertNil(silentMeta["totalDiskSpace"])
        XCTAssertNil(silentMeta["totalFreeDiskSpace"])
    }
}

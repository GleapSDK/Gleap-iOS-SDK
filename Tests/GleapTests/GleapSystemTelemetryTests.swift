import ObjectiveC
import XCTest
@testable import Gleap

final class GleapSystemTelemetryTests: XCTestCase {
    private typealias CollectTelemetry = @convention(c) (AnyClass, Selector, UIWindow?) -> NSDictionary
    private typealias UpdateNetwork = @convention(c) (AnyClass, Selector, NSString?, Bool, Bool) -> Void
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

    func testCollectsLightweightTelemetryFieldsAndNetworkStatus() throws {
        let cls: AnyClass = try XCTUnwrap(NSClassFromString("GleapSystemTelemetry"))
        let updateSel = NSSelectorFromString("updateNetworkStatus:expensive:constrained:")
        let updateMethod = try XCTUnwrap(class_getClassMethod(cls, updateSel))
        let updateFn = unsafeBitCast(method_getImplementation(updateMethod), to: UpdateNetwork.self)
        updateFn(cls, updateSel, "wifi", false, true)

        let collectSel = NSSelectorFromString("collectTelemetryForWindow:")
        let collectMethod = try XCTUnwrap(class_getClassMethod(cls, collectSel))
        let collectFn = unsafeBitCast(method_getImplementation(collectMethod), to: CollectTelemetry.self)
        let telemetry = collectFn(cls, collectSel, nil) as? [String: Any] ?? [:]

        XCTAssertNotNil(telemetry["totalRAM"] as? NSNumber)
        XCTAssertNotNil(telemetry["appRAMUsage"] as? NSNumber)
        XCTAssertNotNil(telemetry["cpuCores"] as? NSNumber)
        XCTAssertNotNil(telemetry["cpuUsage"] as? NSNumber)
        XCTAssertNotNil(telemetry["thermalState"] as? String)
        XCTAssertEqual(telemetry["networkStatus"] as? String, "wifi")
        XCTAssertEqual(telemetry["networkExpensive"] as? Bool, false)
        XCTAssertEqual(telemetry["networkConstrained"] as? Bool, true)
        XCTAssertNotNil(telemetry["orientation"] as? String)
        XCTAssertNotNil(telemetry["colorScheme"] as? String)
        XCTAssertNotNil(telemetry["timezone"] as? String)
        XCTAssertNotNil(telemetry["applicationState"] as? String)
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

    func testDefensiveNilAndInvalidInputGuards() {
        XCTAssertEqual(GleapUIHelper.color(fromHexString: ""), UIColor.clear)
        XCTAssertEqual(GleapUIHelper.color(fromHexString: "   "), UIColor.clear)
        XCTAssertEqual(GleapUIHelper.color(fromHexString: "#"), UIColor.clear)
        XCTAssertEqual(GleapUIHelper.color(fromHexString: "not-hex"), UIColor.clear)
        XCTAssertNotEqual(GleapUIHelper.color(fromHexString: "#485BFF"), UIColor.clear)

        XCTAssertFalse(GleapAttachmentHelper.addAttachment(withPath: ""))
        XCTAssertFalse(GleapAttachmentHelper.addAttachment(with: Data("x".utf8), andName: ""))
    }
}

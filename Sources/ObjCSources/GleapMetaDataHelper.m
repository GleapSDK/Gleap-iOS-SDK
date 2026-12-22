//
//  GleapMetaDataHelper.m
//  
//
//  Created by Lukas Boehler on 25.05.22.
//

#import "GleapMetaDataHelper.h"
#import "GleapMetaDataHelper+Internal.h"
#import <sys/utsname.h>
#import "GleapCore.h"
#import "GleapUIHelper.h"
#import "GleapWindowChecker.h"
#import "GleapSystemTelemetry.h"

@implementation GleapMetaDataHelper

/*
 Returns a shared instance (singleton).
 */
+ (instancetype)sharedInstance
{
    static GleapMetaDataHelper *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[GleapMetaDataHelper alloc] init];
    });
    return sharedInstance;
}

- (id)init {
    self = [super init];
    return self;
}

- (void)startSession {
    self.sessionStart = [[NSDate alloc] init];
    self.lastScreenName = @"";
}

/*
 Returns all meta data as an NSDictionary, without the env data props to ignore.
 */
- (NSDictionary *)getMetaData {
    return [self getMetaDataIncludingDiskSpace: YES];
}

- (NSDictionary *)getMetaDataIncludingDiskSpace:(BOOL)includeDiskSpace {
    // Disabled env data is never gathered, rather than gathered and dropped.
    if (self.envDataDisabled) {
        return @{};
    }
    
    NSMutableDictionary *metaData = [self collectMetaDataIncludingDiskSpace: includeDiskSpace];
    if (self.envDataPropsToIgnore != nil) {
        [metaData removeObjectsForKeys: self.envDataPropsToIgnore];
    }
    return metaData;
}

/*
 Collects all meta data.
 */
- (NSMutableDictionary *)collectMetaDataIncludingDiskSpace:(BOOL)includeDiskSpace {
    UIDevice *currentDevice = [UIDevice currentDevice];
    NSString *deviceName = currentDevice.name;
    NSString *deviceModel = [self getDeviceModelName];
    NSString *systemName = currentDevice.systemName;
    NSString *systemVersion = currentDevice.systemVersion;
    NSString *deviceIdentifier = [[currentDevice identifierForVendor] UUIDString];
    NSString *bundleId = NSBundle.mainBundle.bundleIdentifier;
    NSString *releaseVersionNumber = [NSBundle.mainBundle.infoDictionary objectForKey: @"CFBundleShortVersionString"];
    NSString *buildVersionNumber = [NSBundle.mainBundle.infoDictionary objectForKey: @"CFBundleVersion"];
    NSNumber *sessionDuration = [NSNumber numberWithDouble: [self sessionDuration]];
    NSString *preferredUserLocale = [[[NSBundle mainBundle] preferredLocalizations] firstObject];
    BOOL wasBatteryMonitoringEnabled = currentDevice.isBatteryMonitoringEnabled;
    if (!wasBatteryMonitoringEnabled) {
        [currentDevice setBatteryMonitoringEnabled: YES];
    }
    NSString *batteryLevel = @"Unknown";
    NSString *phoneChargingState = [self getPhoneChargingState];
    if (![phoneChargingState isEqualToString: @"Unknown"]) {
        float level = [currentDevice batteryLevel];
        if (level >= 0.0f) {
            batteryLevel = [NSString stringWithFormat: @"%.f", level * 100.0f];
        }
    }
    if (!wasBatteryMonitoringEnabled) {
        [currentDevice setBatteryMonitoringEnabled: NO];
    }
    NSString *lowPowerModeEnabled = [[NSProcessInfo processInfo] isLowPowerModeEnabled] ? @"true": @"false";
    NSDictionary *diskInfo = includeDiskSpace ? [self getDiskInfo] : nil;
    NSString *buildMode = @"RELEASE";
    #ifdef DEBUG
    buildMode = @"DEBUG";
    #endif
    
    UIWindow *keyWindow = [GleapWindowChecker getKeyWindow];
    UIScreen *screen = keyWindow.windowScene.screen;
    if (screen == nil) {
        // Only without a window (a silent report); the deprecated API is the right fallback there.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        screen = [UIScreen mainScreen];
#pragma clang diagnostic pop
    }
    CGFloat scaleFactor = screen.scale;
    CGRect screenRect = screen.bounds;
    CGFloat screenWidth = screenRect.size.width;
    CGFloat screenHeight = screenRect.size.height;
    

    NSMutableDictionary *metaData = [[NSMutableDictionary alloc] init];
    [metaData addEntriesFromDictionary: [GleapSystemTelemetry collectTelemetryForWindow: keyWindow]];
    [metaData setValue:deviceName forKey:@"deviceName"];
    [metaData setValue:deviceModel forKey:@"deviceModel"];
    [metaData setValue:deviceIdentifier forKey:@"deviceIdentifier"];
    [metaData setValue:bundleId forKey:@"bundleID"];
    [metaData setValue:systemName forKey:@"systemName"];
    [metaData setValue:systemVersion forKey:@"systemVersion"];
    [metaData setValue:buildVersionNumber forKey:@"buildVersionNumber"];
    [metaData setValue:releaseVersionNumber forKey:@"releaseVersionNumber"];
    [metaData setValue:sessionDuration forKey:@"sessionDuration"];
    [metaData setValue:_lastScreenName forKey:@"lastScreenName"];
    [metaData setValue:preferredUserLocale forKey:@"preferredUserLocale"];
    [metaData setValue:[self getApplicationTypeAsString] forKey:@"sdkType"];
    [metaData setValue:SDK_VERSION forKey:@"sdkVersion"];
    [metaData setValue:buildMode forKey:@"buildMode"];
    [metaData setValue:batteryLevel forKey:@"batteryLevel"];
    [metaData setValue:phoneChargingState forKey:@"phoneChargingStatus"];
    [metaData setValue:lowPowerModeEnabled forKey:@"batterySaveMode"];
    if (diskInfo != nil) {
        [metaData setValue:[diskInfo objectForKey:@"totalSpace"] forKey:@"totalDiskSpace"];
        [metaData setValue:[diskInfo objectForKey:@"totalFreeSpace"] forKey:@"totalFreeDiskSpace"];
    }
    [metaData setValue:@(scaleFactor) forKey:@"devicePixelRatio"];
    [metaData setValue:@(screenWidth) forKey:@"screenWidth"];
    [metaData setValue:@(screenHeight) forKey:@"screenHeight"];
    return metaData;
}

- (void)updateLastScreenName {
    _lastScreenName = [GleapUIHelper getTopMostViewControllerName];
}

/**
 Returns the application type.
 */
- (NSString *)getApplicationTypeAsString {
    NSString *applicationType = @"iOS";
    if (Gleap.sharedInstance.applicationType == FLUTTER) {
        applicationType = @"Flutter/iOS";
    } else if (Gleap.sharedInstance.applicationType == REACTNATIVE) {
        applicationType = @"ReactNative/iOS";
    } else if (Gleap.sharedInstance.applicationType == CORDOVA) {
        applicationType = @"Cordova/iOS";
    } else if (Gleap.sharedInstance.applicationType == CAPACITOR) {
        applicationType = @"Capacitor/iOS";
    }
    return applicationType;
}

/**
    Returns the device model name.
 */
- (NSString*)getDeviceModelName
{
    struct utsname systemInfo;
    uname(&systemInfo);
    return [NSString stringWithCString: systemInfo.machine
                              encoding:NSUTF8StringEncoding];
}

/*
 Returns the session's duration.
 */
- (double)sessionDuration {
    return [_sessionStart timeIntervalSinceNow] * -1.0;
}

/**
 Returns the charging status.
 */
- (NSString *)getPhoneChargingState {
    UIDevice *currentDevice = [UIDevice currentDevice];
    switch ([currentDevice batteryState]) {
        case UIDeviceBatteryStateCharging:
            return @"Charging";
        case UIDeviceBatteryStateFull:
            return @"Full";
        case UIDeviceBatteryStateUnplugged:
            return @"Unplugged";
        case UIDeviceBatteryStateUnknown:
            return @"Unknown";
    }
    
    return @"Unknown";
}

/**
 Returns the disc capacities.
 */
- (NSDictionary *)getDiskInfo {
    NSString* totalSpace = @"Unknown";
    NSString* totalFreeSpace = @"Unknown";
    NSError *error = nil;
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docPath = [paths lastObject];
    NSDictionary *dictionary = docPath != nil ? [[NSFileManager defaultManager] attributesOfFileSystemForPath:docPath error: &error] : nil;
    if (dictionary) {
        NSNumber *fileSystemSizeInBytes = [dictionary objectForKey: NSFileSystemSize];
        NSNumber *freeFileSystemSizeInBytes = [dictionary objectForKey:NSFileSystemFreeSize];
        totalSpace = [NSString stringWithFormat: @"%llu", ([fileSystemSizeInBytes unsignedLongLongValue]/1000ll/1000ll/1000ll)];
        totalFreeSpace = [NSString stringWithFormat: @"%llu", ([freeFileSystemSizeInBytes unsignedLongLongValue]/1000ll/1000ll/1000ll)];
        
        NSURL *homePathURL = [[NSURL alloc] initFileURLWithPath: NSHomeDirectory()];
        id resourceResults = [homePathURL resourceValuesForKeys:@[NSURLVolumeAvailableCapacityForImportantUsageKey] error:nil];
        if (resourceResults[NSURLVolumeAvailableCapacityForImportantUsageKey] != nil) {
            totalFreeSpace = [NSString stringWithFormat: @"%lld", ([resourceResults[NSURLVolumeAvailableCapacityForImportantUsageKey] longLongValue] / 1000ll / 1000ll / 1000ll)];
        }
    }
    
    return @{
        @"totalSpace": totalSpace,
        @"totalFreeSpace": totalFreeSpace,
    };
}

@end

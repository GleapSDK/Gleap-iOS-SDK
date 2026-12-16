//
//  GleapAppInfo.h
//  Gleap
//
//  The app's version and build as the App Store shows them, sent with session start and identify
//  so the dashboard can target contacts by the app version they run.
//

#import <Foundation/Foundation.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapAppInfo : NSObject

/// `version` (CFBundleShortVersionString) and `build` (CFBundleVersion) from an Info.plist
/// dictionary, trimmed; a missing, empty or non-text value is left out.
+ (NSDictionary<NSString *, NSString *> *)appInfoFromInfoDictionary:(nullable NSDictionary *)info;

/// What a session request reports about the device and the app: `platform`, `deviceType` and
/// `app` (the running app's version and build). `app` is left out when `body` already has one:
/// that is the app's own custom data key and stays as it is.
+ (NSDictionary<NSString *, id> *)sessionFieldsFor:(nullable NSDictionary *)body;

@end

NS_ASSUME_NONNULL_END

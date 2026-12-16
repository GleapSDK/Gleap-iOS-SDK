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

/// What identify reports about the device: `platform` and `deviceType`.
+ (NSDictionary<NSString *, id> *)deviceFields;

/// What session start reports: `deviceFields` and `app` (the running app's version and build).
+ (NSDictionary<NSString *, id> *)sessionFields;

@end

NS_ASSUME_NONNULL_END

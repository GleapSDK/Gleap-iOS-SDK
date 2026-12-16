//
//  GleapAppInfo.m
//  Gleap
//

#import "GleapAppInfo.h"
#import "GleapSessionHelper.h"

static NSString *const kGleapAppVersionKey = @"CFBundleShortVersionString";
static NSString *const kGleapAppBuildKey = @"CFBundleVersion";

@implementation GleapAppInfo

+ (nullable NSString *)textOf:(nullable id)value {
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *text =
        [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return text.length > 0 ? text : nil;
}

+ (NSDictionary<NSString *, NSString *> *)appInfoFromInfoDictionary:(nullable NSDictionary *)info {
    NSMutableDictionary<NSString *, NSString *> *appInfo = [NSMutableDictionary dictionary];
    if (![info isKindOfClass:[NSDictionary class]]) {
        return appInfo;
    }
    NSString *version = [self textOf:info[kGleapAppVersionKey]];
    if (version != nil) {
        appInfo[@"version"] = version;
    }
    NSString *build = [self textOf:info[kGleapAppBuildKey]];
    if (build != nil) {
        appInfo[@"build"] = build;
    }
    return appInfo;
}

+ (NSDictionary<NSString *, NSString *> *)currentAppInfo {
    return [self appInfoFromInfoDictionary:NSBundle.mainBundle.infoDictionary];
}

+ (NSDictionary<NSString *, id> *)deviceFields {
    return @{
        @"platform" : @"iOS",
        @"deviceType" : [GleapSessionHelper getDeviceType],
    };
}

+ (NSDictionary<NSString *, id> *)sessionFields {
    NSMutableDictionary<NSString *, id> *fields = [[self deviceFields] mutableCopy];
    fields[@"app"] = [self currentAppInfo];
    return fields;
}

@end

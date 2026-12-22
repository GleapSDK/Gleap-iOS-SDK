//
//  GleapNetworkLogSanitizer.h
//  Gleap
//
//  Removes sensitive data from network logs before they leave the device.
//
//  Internal to the Gleap SDK. This header is only public because every header in
//  Sources/ObjCSources is; it is not part of the supported API and may change without
//  notice. Use the Gleap class (GleapCore.h) instead.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface GleapNetworkLogSanitizer : NSObject

/*
 Hosts that are never logged: Gleap's own API traffic.
 */
+ (NSArray<NSString *> *)defaultBlacklist;

/*
 YES when the URL contains one of the blacklist entries or a default Gleap host.
 */
+ (BOOL)isURLBlacklisted:(nullable NSString *)url blacklist:(nullable NSArray *)blacklist;

/*
 Returns sanitized copies of the network log entries:
 - entries whose URL matches the blacklist (or a Gleap host) are dropped,
 - request and response headers named like an ignored prop are removed (case-insensitive),
 - credential headers (Authorization, Cookie, Set-Cookie, X-Api-Key, Gleap-Hash, ...) keep their
   name and get the value "[REDACTED]",
 - URL user info becomes "***@" and credential parameters in the query or fragment (token,
   access_token, password, sig, ...) get the value "[REDACTED]",
 - ignored props are removed from JSON bodies at any depth (a prop with dots is also a path
   from the root, e.g. "user.password"), from form-encoded bodies and from the URL's query and
   fragment; a cut JSON body that holds an ignored object or array is replaced as a whole.
 Entries that are not dictionaries are dropped. Bodies that do not change stay byte-identical.
 */
+ (NSArray<NSDictionary *> *)sanitizeNetworkLogs:(nullable NSArray *)networkLogs
                                    propsToIgnore:(nullable NSArray *)propsToIgnore
                                        blacklist:(nullable NSArray *)blacklist;

@end

NS_ASSUME_NONNULL_END

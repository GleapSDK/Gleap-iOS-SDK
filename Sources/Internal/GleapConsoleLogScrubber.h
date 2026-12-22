//
//  GleapConsoleLogScrubber.h
//  Gleap
//

#import <Foundation/Foundation.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// Masks credentials in console log text: private keys, URL user info and secret query
/// parameters, Authorization and Cookie values, secret key/value pairs, JWTs and Bearer/Basic tokens.
GLEAP_INTERNAL
@interface GleapConsoleLogScrubber : NSObject

/// The text with every credential it recognizes replaced by `[REDACTED]`; nil gives an empty string.
+ (NSString *)scrubLogText:(nullable NSString *)text;

@end

NS_ASSUME_NONNULL_END

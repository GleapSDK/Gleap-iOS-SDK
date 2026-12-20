//
//  GleapConsoleLogScrubber.h
//  Gleap
//

#import <Foundation/Foundation.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapConsoleLogScrubber : NSObject

/// Redacts common credential patterns (Bearer/Basic tokens, JWTs, Authorization/Cookie headers,
/// and api_key/password/secret/token assignments) from a console or OSLog line.
+ (NSString *)scrubLine:(nullable NSString *)line;

@end

NS_ASSUME_NONNULL_END

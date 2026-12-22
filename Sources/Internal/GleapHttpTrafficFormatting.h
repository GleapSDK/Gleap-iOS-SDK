//
//  GleapHttpTrafficFormatting.h
//  Gleap
//

#import <Foundation/Foundation.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapHttpTrafficFormatting : NSObject

/// Per-body capture limit in bytes.
+ (NSUInteger)bodyLimit;

/// Placeholder strings for non-captured bodies.
+ (NSString *)binaryBodyPlaceholder;
+ (NSString *)streamingBodyPlaceholder;
+ (NSString *)notCapturedBodyPlaceholder;

/// Converts HTTP header values to strings.
+ (NSDictionary<NSString *, NSString *> *)stringHeaders:(nullable NSDictionary *)headers;

/// Case-insensitive header lookup.
+ (nullable NSString *)headerValue:(nullable NSDictionary *)headers name:(NSString *)name;

/// Whether the Content-Type describes a streaming response.
+ (BOOL)isStreamingContentType:(nullable NSString *)contentType;

/// Whether the Content-Type describes a textual payload.
+ (BOOL)isTextContentType:(nullable NSString *)contentType;

/// Formats captured payload bytes into a bounded string or placeholder.
+ (NSString *)bodyStringForData:(nullable NSData *)data
                    contentType:(nullable NSString *)contentType
                     totalBytes:(unsigned long long)totalBytes;

/// Formats an NSError into a concise log description.
+ (nullable NSString *)errorTextForError:(nullable NSError *)error;

/// Standard HTTP reason phrase for a status code.
+ (NSString *)statusTextForCode:(NSInteger)status;

/// Parses an ISO 8601 timestamp string (with or without fractional seconds).
+ (nullable NSDate *)parseLogDate:(nullable id)value;

@end

NS_ASSUME_NONNULL_END

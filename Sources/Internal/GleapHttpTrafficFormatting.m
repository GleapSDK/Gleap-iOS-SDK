//
//  GleapHttpTrafficFormatting.m
//  Gleap
//

#import "GleapHttpTrafficFormatting.h"

static NSUInteger const kGleapNetworkBodyLimit = 150000;
static NSString *const kGleapBodyBinary = @"[binary body omitted]";
static NSString *const kGleapBodyStreaming = @"[streaming body omitted]";
static NSString *const kGleapBodyNotCaptured = @"[body not captured]";

@implementation GleapHttpTrafficFormatting

+ (NSUInteger)bodyLimit {
    return kGleapNetworkBodyLimit;
}

+ (NSString *)binaryBodyPlaceholder {
    return kGleapBodyBinary;
}

+ (NSString *)streamingBodyPlaceholder {
    return kGleapBodyStreaming;
}

+ (NSString *)notCapturedBodyPlaceholder {
    return kGleapBodyNotCaptured;
}

+ (NSDictionary<NSString *, NSString *> *)stringHeaders:(NSDictionary *)headers {
    NSMutableDictionary<NSString *, NSString *> *result = [NSMutableDictionary dictionary];
    if (![headers isKindOfClass:[NSDictionary class]]) {
        return result;
    }
    for (id key in headers) {
        id value = headers[key];
        if (![key isKindOfClass:[NSString class]]) {
            continue;
        }
        if ([value isKindOfClass:[NSString class]]) {
            result[key] = value;
        } else if ([value isKindOfClass:[NSArray class]]) {
            result[key] = [(NSArray *)value componentsJoinedByString:@", "];
        } else if (value != nil) {
            result[key] = [value description];
        }
    }
    return result;
}

+ (NSString *)headerValue:(NSDictionary *)headers name:(NSString *)name {
    if (![headers isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    for (id key in headers) {
        if ([key isKindOfClass:[NSString class]] && [(NSString *)key caseInsensitiveCompare:name] == NSOrderedSame) {
            id value = headers[key];
            return [value isKindOfClass:[NSString class]] ? value : nil;
        }
    }
    return nil;
}

+ (BOOL)isStreamingContentType:(NSString *)contentType {
    if (contentType.length == 0) {
        return NO;
    }
    NSString *type = [contentType lowercaseString];
    for (NSString *streamingType in
         @[ @"text/event-stream", @"x-ndjson", @"stream+json", @"multipart/x-mixed-replace", @"grpc" ]) {
        if ([type containsString:streamingType]) {
            return YES;
        }
    }
    return NO;
}

+ (BOOL)isTextContentType:(NSString *)contentType {
    if (contentType.length == 0) {
        return NO;
    }
    NSString *type = [contentType lowercaseString];
    for (NSString *textType in @[ @"json", @"xml", @"text/", @"javascript", @"x-www-form-urlencoded", @"graphql" ]) {
        if ([type containsString:textType]) {
            return YES;
        }
    }
    return NO;
}

+ (NSString *)bodyStringForData:(NSData *)data
                    contentType:(NSString *)contentType
                     totalBytes:(unsigned long long)totalBytes {
    if (data == nil || data.length == 0) {
        return @"";
    }
    if ([self isStreamingContentType:contentType]) {
        return kGleapBodyStreaming;
    }
    BOOL knownText = [self isTextContentType:contentType];
    if (contentType.length > 0 && !knownText) {
        return kGleapBodyBinary;
    }

    NSData *bytes =
        data.length > kGleapNetworkBodyLimit ? [data subdataWithRange:NSMakeRange(0, kGleapNetworkBodyLimit)] : data;
    NSString *text = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
    for (NSUInteger trim = 1; text == nil && trim <= 3 && bytes.length > trim && totalBytes > bytes.length; trim++) {
        text = [[NSString alloc] initWithData:[bytes subdataWithRange:NSMakeRange(0, bytes.length - trim)]
                                     encoding:NSUTF8StringEncoding];
    }
    if (text == nil && knownText) {
        text = [[NSString alloc] initWithData:bytes encoding:NSISOLatin1StringEncoding];
    }
    // Without a content type, NUL bytes tell a binary body whose bytes happen to be valid UTF-8.
    BOOL untypedBinary = !knownText && memchr(bytes.bytes, 0, bytes.length) != NULL;
    if (text == nil || untypedBinary) {
        return kGleapBodyBinary;
    }
    if (totalBytes > bytes.length) {
        return [text stringByAppendingFormat:@"\n… [truncated, %llu bytes]", totalBytes];
    }
    return text;
}

+ (NSString *)errorTextForError:(NSError *)error {
    if (error == nil) {
        return nil;
    }
    NSString *description = error.localizedDescription ?: @"Request failed";
    return [NSString stringWithFormat:@"%@ (%@ %ld)", description, error.domain ?: @"", (long)error.code];
}

+ (NSString *)statusTextForCode:(NSInteger)status {
    static NSDictionary<NSNumber *, NSString *> *reasonPhrases = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        reasonPhrases = @{
            @200 : @"OK",
            @201 : @"Created",
            @202 : @"Accepted",
            @204 : @"No Content",
            @206 : @"Partial Content",
            @301 : @"Moved Permanently",
            @302 : @"Found",
            @303 : @"See Other",
            @304 : @"Not Modified",
            @307 : @"Temporary Redirect",
            @308 : @"Permanent Redirect",
            @400 : @"Bad Request",
            @401 : @"Unauthorized",
            @402 : @"Payment Required",
            @403 : @"Forbidden",
            @404 : @"Not Found",
            @405 : @"Method Not Allowed",
            @406 : @"Not Acceptable",
            @408 : @"Request Timeout",
            @409 : @"Conflict",
            @410 : @"Gone",
            @412 : @"Precondition Failed",
            @413 : @"Content Too Large",
            @415 : @"Unsupported Media Type",
            @422 : @"Unprocessable Content",
            @429 : @"Too Many Requests",
            @500 : @"Internal Server Error",
            @501 : @"Not Implemented",
            @502 : @"Bad Gateway",
            @503 : @"Service Unavailable",
            @504 : @"Gateway Timeout"
        };
    });
    NSString *phrase = reasonPhrases[@(status)];
    if (phrase != nil) {
        return phrase;
    }
    return [[NSHTTPURLResponse localizedStringForStatusCode:status] capitalizedString] ?: @"";
}

+ (NSDate *)parseLogDate:(id)value {
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    static NSISO8601DateFormatter *withFraction = nil;
    static NSISO8601DateFormatter *withoutFraction = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        withFraction = [[NSISO8601DateFormatter alloc] init];
        withFraction.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        withoutFraction = [[NSISO8601DateFormatter alloc] init];
        withoutFraction.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    });
    return [withFraction dateFromString:value] ?: [withoutFraction dateFromString:value];
}

@end

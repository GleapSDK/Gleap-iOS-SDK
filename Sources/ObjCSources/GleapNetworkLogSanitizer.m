//
//  GleapNetworkLogSanitizer.m
//  Gleap
//
//  Removes sensitive data from network logs before they leave the device.
//

#import "GleapNetworkLogSanitizer.h"

static NSString * const kGleapRedactedValue = @"[REDACTED]";
static NSString * const kGleapBodyRedacted = @"[body redacted]";
static NSInteger const kGleapMaxRedactionDepth = 64;

@implementation GleapNetworkLogSanitizer

+ (NSArray<NSString *> *)defaultBlacklist {
    return @[@"gleap.io", @"gleap.ai"];
}

// Credential headers are masked even when no prop is configured: a support tool should
// never show a customer's bearer token or session cookie.
+ (NSSet<NSString *> *)maskedHeaders {
    static NSSet *maskedHeaders = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        maskedHeaders = [NSSet setWithArray: @[
            @"authorization",
            @"proxy-authorization",
            @"cookie",
            @"set-cookie",
            @"x-api-key",
            @"api-key",
            @"x-auth-token",
            @"x-access-token",
            @"x-csrf-token",
            @"x-xsrf-token",
            @"x-session-token",
            @"x-amz-security-token",
            @"api-token",
            @"gleap-hash",
            @"gleap-grant",
            @"x-file-session"
        ]];
    });
    return maskedHeaders;
}

// Credentials in a URL's query or fragment, also as the last part of a bracketed name
// (user[password], user%5Bpassword%5D). Their values are masked; an empty value stays empty.
+ (NSRegularExpression *)sensitiveURLParameterExpression {
    static NSRegularExpression *expression = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *names = @"token|access_token|id_token|refresh_token|api_key|apikey|password|secret|jwt|x-amz-security-token|x-amz-signature|sig";
        NSString *pattern = [NSString stringWithFormat: @"([?&#](?:[^=&#?\\[]*(?:\\[|%%5B))?(?:%@)(?:\\]|%%5D)?=)[^&#]+", names];
        expression = [NSRegularExpression regularExpressionWithPattern: pattern options: NSRegularExpressionCaseInsensitive error: nil];
    });
    return expression;
}

+ (NSCache<NSString *, NSRegularExpression *> *)regexCache {
    static NSCache *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 64;
    });
    return cache;
}

+ (NSArray<NSString *> *)normalizedStrings:(NSArray *)input {
    NSMutableArray *result = [NSMutableArray array];
    if (![input isKindOfClass: [NSArray class]]) {
        return result;
    }
    for (id item in input) {
        if (![item isKindOfClass: [NSString class]]) {
            continue;
        }
        NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length > 0 && ![result containsObject: trimmed]) {
            [result addObject: trimmed];
        }
    }
    return result;
}

+ (BOOL)isURLBlacklisted:(NSString *)url blacklist:(NSArray *)blacklist {
    if (![url isKindOfClass: [NSString class]] || url.length == 0) {
        return NO;
    }
    NSArray *entries = [[self defaultBlacklist] arrayByAddingObjectsFromArray: [self normalizedStrings: blacklist]];
    for (NSString *entry in entries) {
        if ([url rangeOfString: entry options: NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

+ (NSArray<NSDictionary *> *)sanitizeNetworkLogs:(NSArray *)networkLogs
                                    propsToIgnore:(NSArray *)propsToIgnore
                                        blacklist:(NSArray *)blacklist {
    NSMutableArray *result = [NSMutableArray array];
    if (![networkLogs isKindOfClass: [NSArray class]]) {
        return result;
    }

    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    NSMutableArray<NSArray<NSString *> *> *paths = [NSMutableArray array];
    for (NSString *prop in [self normalizedStrings: propsToIgnore]) {
        NSString *lowercaseProp = [prop lowercaseString];
        [keys addObject: lowercaseProp];
        if ([lowercaseProp containsString: @"."]) {
            NSArray *segments = [lowercaseProp componentsSeparatedByString: @"."];
            if (![segments containsObject: @""]) {
                [paths addObject: segments];
            }
        }
    }

    for (id entry in networkLogs) {
        if (![entry isKindOfClass: [NSDictionary class]]) {
            continue;
        }
        @try {
            NSMutableDictionary *log = [(NSDictionary *)entry mutableCopy];
            NSString *url = [log[@"url"] isKindOfClass: [NSString class]] ? log[@"url"] : nil;
            if ([self isURLBlacklisted: url blacklist: blacklist]) {
                continue;
            }
            if (url != nil) {
                log[@"url"] = [self sanitizeURL: url keys: keys];
            }

            if ([log[@"request"] isKindOfClass: [NSDictionary class]]) {
                NSMutableDictionary *request = [log[@"request"] mutableCopy];
                NSString *contentType = [self headerValue: @"content-type" inHeaders: request[@"headers"]];
                if ([request[@"headers"] isKindOfClass: [NSDictionary class]]) {
                    request[@"headers"] = [self redactHeaders: request[@"headers"] keys: keys];
                }
                if (request[@"payload"] != nil) {
                    request[@"payload"] = [self redactBody: request[@"payload"] contentType: contentType keys: keys paths: paths];
                }
                log[@"request"] = request;
            }

            if ([log[@"response"] isKindOfClass: [NSDictionary class]]) {
                NSMutableDictionary *response = [log[@"response"] mutableCopy];
                NSString *contentType = [self headerValue: @"content-type" inHeaders: response[@"headers"]];
                if (contentType == nil && [response[@"contentType"] isKindOfClass: [NSString class]]) {
                    contentType = response[@"contentType"];
                }
                if ([response[@"headers"] isKindOfClass: [NSDictionary class]]) {
                    response[@"headers"] = [self redactHeaders: response[@"headers"] keys: keys];
                }
                if (response[@"responseText"] != nil) {
                    response[@"responseText"] = [self redactBody: response[@"responseText"] contentType: contentType keys: keys paths: paths];
                }
                log[@"response"] = response;
            }

            [result addObject: log];
        } @catch (NSException *exception) {
            // An entry that cannot be sanitized is dropped rather than sent unredacted.
        }
    }

    return result;
}

#pragma mark - Headers

+ (NSString *)headerValue:(NSString *)name inHeaders:(id)headers {
    if (![headers isKindOfClass: [NSDictionary class]]) {
        return nil;
    }
    for (id key in (NSDictionary *)headers) {
        if ([key isKindOfClass: [NSString class]] && [(NSString *)key caseInsensitiveCompare: name] == NSOrderedSame) {
            id value = ((NSDictionary *)headers)[key];
            if ([value isKindOfClass: [NSString class]]) {
                return value;
            }
            if ([value isKindOfClass: [NSArray class]] && [[(NSArray *)value firstObject] isKindOfClass: [NSString class]]) {
                return [(NSArray *)value firstObject];
            }
        }
    }
    return nil;
}

+ (NSDictionary *)redactHeaders:(NSDictionary *)headers keys:(NSSet<NSString *> *)keys {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (id key in headers) {
        if (![key isKindOfClass: [NSString class]]) {
            continue;
        }
        NSString *lowercaseKey = [(NSString *)key lowercaseString];
        if ([keys containsObject: lowercaseKey]) {
            continue;
        }
        result[key] = [[self maskedHeaders] containsObject: lowercaseKey] ? kGleapRedactedValue : headers[key];
    }
    return result;
}

#pragma mark - Bodies

+ (id)redactBody:(id)body contentType:(NSString *)contentType keys:(NSSet<NSString *> *)keys paths:(NSArray<NSArray<NSString *> *> *)paths {
    if (keys.count == 0 || body == nil) {
        return body;
    }

    if ([body isKindOfClass: [NSDictionary class]] || [body isKindOfClass: [NSArray class]]) {
        // Wrapper SDKs may hand over already parsed bodies. Fail closed if the object cannot be copied.
        if (![NSJSONSerialization isValidJSONObject: body]) {
            return kGleapBodyRedacted;
        }
        NSData *data = [NSJSONSerialization dataWithJSONObject: body options: 0 error: nil];
        id copy = data ? [NSJSONSerialization JSONObjectWithData: data options: NSJSONReadingMutableContainers error: nil] : nil;
        if (copy == nil) {
            return kGleapBodyRedacted;
        }
        [self removeKeys: keys paths: paths fromJSONObject: copy];
        return copy;
    }

    if (![body isKindOfClass: [NSString class]]) {
        return body;
    }

    NSString *text = (NSString *)body;
    NSString *trimmed = [text stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed hasPrefix: @"{"] || [trimmed hasPrefix: @"["]) {
        NSData *data = [trimmed dataUsingEncoding: NSUTF8StringEncoding];
        id json = data ? [NSJSONSerialization JSONObjectWithData: data options: NSJSONReadingMutableContainers error: nil] : nil;
        if (json == nil) {
            // Cut at the size limit (or broken): the keys can't be removed, so mask their values.
            return [self maskKeys: keys paths: paths inUnparsableJSON: text];
        }
        if (![self removeKeys: keys paths: paths fromJSONObject: json]) {
            return text;
        }
        NSData *output = [NSJSONSerialization dataWithJSONObject: json options: NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes error: nil];
        NSString *outputString = output ? [[NSString alloc] initWithData: output encoding: NSUTF8StringEncoding] : nil;
        return outputString ?: kGleapBodyRedacted;
    }

    BOOL isFormContentType = [contentType isKindOfClass: [NSString class]] && [[contentType lowercaseString] containsString: @"x-www-form-urlencoded"];
    if (isFormContentType || [self looksLikeFormBody: text]) {
        return [self redactFormString: text keys: keys];
    }

    return text;
}

// Removes ignored keys at any depth and along dotted paths. Returns YES when something was removed.
+ (BOOL)removeKeys:(NSSet<NSString *> *)keys paths:(NSArray<NSArray<NSString *> *> *)paths fromJSONObject:(id)json {
    BOOL changed = [self removeKeys: keys fromJSONObject: json depth: 0];
    for (NSArray<NSString *> *path in paths) {
        changed = [self removePath: path index: 0 fromJSONObject: json depth: 0] || changed;
    }
    return changed;
}

+ (BOOL)removeKeys:(NSSet<NSString *> *)keys fromJSONObject:(id)json depth:(NSInteger)depth {
    if (depth > kGleapMaxRedactionDepth) {
        return NO;
    }
    BOOL changed = NO;
    if ([json isKindOfClass: [NSMutableDictionary class]]) {
        NSMutableDictionary *dictionary = (NSMutableDictionary *)json;
        for (id key in [dictionary allKeys]) {
            if ([key isKindOfClass: [NSString class]] && [keys containsObject: [(NSString *)key lowercaseString]]) {
                [dictionary removeObjectForKey: key];
                changed = YES;
            } else {
                changed = [self removeKeys: keys fromJSONObject: dictionary[key] depth: depth + 1] || changed;
            }
        }
    } else if ([json isKindOfClass: [NSMutableArray class]]) {
        for (id item in (NSMutableArray *)json) {
            changed = [self removeKeys: keys fromJSONObject: item depth: depth + 1] || changed;
        }
    }
    return changed;
}

+ (BOOL)removePath:(NSArray<NSString *> *)path index:(NSUInteger)index fromJSONObject:(id)json depth:(NSInteger)depth {
    if (index >= path.count || depth > kGleapMaxRedactionDepth) {
        return NO;
    }
    BOOL changed = NO;
    if ([json isKindOfClass: [NSMutableArray class]]) {
        // Arrays are transparent: "items.token" applies to every item.
        for (id item in (NSMutableArray *)json) {
            changed = [self removePath: path index: index fromJSONObject: item depth: depth + 1] || changed;
        }
    } else if ([json isKindOfClass: [NSMutableDictionary class]]) {
        NSMutableDictionary *dictionary = (NSMutableDictionary *)json;
        NSString *segment = path[index];
        for (id key in [dictionary allKeys]) {
            if (![key isKindOfClass: [NSString class]] || ![[(NSString *)key lowercaseString] isEqualToString: segment]) {
                continue;
            }
            if (index == path.count - 1) {
                [dictionary removeObjectForKey: key];
                changed = YES;
            } else {
                changed = [self removePath: path index: index + 1 fromJSONObject: dictionary[key] depth: depth + 1] || changed;
            }
        }
    }
    return changed;
}

/*
 Replaces the values of ignored keys in JSON text that does not parse, e.g. a body cut at the
 size limit: strings (also one cut at the end), numbers, booleans and null become "[REDACTED]".
 Objects and arrays stay; their own keys are matched separately. A dotted prop also masks its
 last segment, since the path can't be followed in broken JSON.
 */
+ (NSRegularExpression *)cachedRegexWithPattern:(NSString *)pattern {
    NSCache<NSString *, NSRegularExpression *> *cache = [self regexCache];
    NSRegularExpression *cached = [cache objectForKey: pattern];
    if (cached != nil) {
        return cached;
    }
    NSRegularExpression *compiled = [NSRegularExpression regularExpressionWithPattern: pattern options: NSRegularExpressionCaseInsensitive error: nil];
    if (compiled != nil) {
        [cache setObject: compiled forKey: pattern];
    }
    return compiled;
}

+ (NSString *)maskKeys:(NSSet<NSString *> *)keys paths:(NSArray<NSArray<NSString *> *> *)paths inUnparsableJSON:(NSString *)text {
    NSMutableSet<NSString *> *names = [NSMutableSet setWithSet: keys];
    for (NSArray<NSString *> *path in paths) {
        if (path.lastObject.length > 0) {
            [names addObject: path.lastObject];
        }
    }
    NSMutableArray<NSString *> *alternatives = [NSMutableArray array];
    for (NSString *name in [names.allObjects sortedArrayUsingSelector: @selector(compare:)]) {
        [alternatives addObject: [NSRegularExpression escapedPatternForString: name]];
    }
    if (alternatives.count == 0) {
        return text;
    }
    NSString *joined = [alternatives componentsJoinedByString: @"|"];
    NSString *containerPattern = [NSString stringWithFormat: @"\"(%@)\"\\s*:\\s*[\\{\\[]", joined];
    NSString *scalarPattern = [NSString stringWithFormat: @"\"(%@)\"(\\s*:\\s*)(\"(?:[^\"\\\\]|\\\\.)*\"?|-?\\d[0-9.eE+-]*|true|false|null)", joined];
    NSRegularExpression *containerExpression = [self cachedRegexWithPattern: containerPattern];
    NSRegularExpression *expression = [self cachedRegexWithPattern: scalarPattern];
    if (containerExpression == nil || expression == nil) {
        return kGleapBodyRedacted;
    }
    // Keep the truncation marker out of reach: a string cut at the limit has no closing quote
    // and would otherwise run into it.
    NSString *head = text;
    NSString *marker = @"";
    NSRange markerRange = [text rangeOfString: @"\n… [truncated, " options: NSBackwardsSearch];
    if (markerRange.location != NSNotFound && [text hasSuffix: @"]"]) {
        head = [text substringToIndex: markerRange.location];
        marker = [text substringFromIndex: markerRange.location];
    }
    // An ignored key holding a nested object or array in truncated JSON cannot be safely masked
    // with regex without risking leaking nested secrets, so fail closed.
    if ([containerExpression firstMatchInString: head options: 0 range: NSMakeRange(0, head.length)] != nil) {
        return kGleapBodyRedacted;
    }
    NSString *masked = [expression stringByReplacingMatchesInString: head options: 0 range: NSMakeRange(0, head.length) withTemplate: @"\"$1\"$2\"[REDACTED]\""];
    if (masked == nil) {
        return kGleapBodyRedacted;
    }
    if ([masked isEqualToString: head]) {
        return text;
    }
    return [masked stringByAppendingString: marker];
}

+ (BOOL)looksLikeFormBody:(NSString *)text {
    if (text.length == 0 || text.length > 200000) {
        return NO;
    }
    static NSRegularExpression *formExpression = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formExpression = [NSRegularExpression regularExpressionWithPattern: @"^[^=&\\s]+=[^&\\s]*(&[^=&\\s]+=[^&\\s]*)*$" options: 0 error: nil];
    });
    return [formExpression numberOfMatchesInString: text options: 0 range: NSMakeRange(0, text.length)] > 0;
}

+ (NSString *)redactFormString:(NSString *)text keys:(NSSet<NSString *> *)keys {
    NSArray *pairs = [text componentsSeparatedByString: @"&"];
    NSMutableArray *kept = [NSMutableArray arrayWithCapacity: pairs.count];
    BOOL changed = NO;
    for (NSString *pair in pairs) {
        NSString *name = [[pair componentsSeparatedByString: @"="] firstObject] ?: @"";
        NSString *decodedName = [[name stringByReplacingOccurrencesOfString: @"+" withString: @" "] stringByRemovingPercentEncoding] ?: name;
        if (name.length > 0 && [keys containsObject: [decodedName lowercaseString]]) {
            changed = YES;
            continue;
        }
        [kept addObject: pair];
    }
    return changed ? [kept componentsJoinedByString: @"&"] : text;
}

+ (NSString *)stripUserInfoFromURL:(NSString *)url {
    NSRange schemeSep = [url rangeOfString: @"://"];
    if (schemeSep.location == NSNotFound) {
        return url;
    }
    NSUInteger authorityStart = NSMaxRange(schemeSep);
    NSRange searchRange = NSMakeRange(authorityStart, url.length - authorityStart);
    NSRange authorityEndRange = [url rangeOfCharacterFromSet: [NSCharacterSet characterSetWithCharactersInString: @"/?#"] options: 0 range: searchRange];
    NSUInteger authorityEnd = authorityEndRange.location != NSNotFound ? authorityEndRange.location : url.length;
    NSRange authorityRange = NSMakeRange(authorityStart, authorityEnd - authorityStart);
    NSRange atRange = [url rangeOfString: @"@" options: NSBackwardsSearch range: authorityRange];
    if (atRange.location == NSNotFound) {
        return url;
    }
    NSString *prefix = [url substringToIndex: authorityStart];
    NSString *suffix = [url substringFromIndex: atRange.location];
    return [NSString stringWithFormat: @"%@***%@", prefix, suffix];
}

+ (NSString *)sanitizeURL:(NSString *)url keys:(NSSet<NSString *> *)keys {
    NSString *sanitized = [self stripUserInfoFromURL: url];
    NSRegularExpression *expression = [self sensitiveURLParameterExpression];
    if (expression != nil) {
        sanitized = [expression stringByReplacingMatchesInString: sanitized options: 0 range: NSMakeRange(0, sanitized.length) withTemplate: @"$1[REDACTED]"];
    }
    return keys.count > 0 ? [self redactQueryOfURL: sanitized keys: keys] : sanitized;
}

+ (NSString *)redactQueryOfURL:(NSString *)url keys:(NSSet<NSString *> *)keys {
    NSRange queryStart = [url rangeOfString: @"?"];
    NSRange fragmentStart = [url rangeOfString: @"#"];
    if (queryStart.location == NSNotFound && fragmentStart.location == NSNotFound) {
        return url;
    }

    NSString *base = url;
    NSString *query = nil;
    NSString *fragment = nil;

    if (fragmentStart.location != NSNotFound) {
        fragment = [url substringFromIndex: fragmentStart.location + 1];
        base = [url substringToIndex: fragmentStart.location];
    }
    NSRange queryInBase = [base rangeOfString: @"?"];
    if (queryInBase.location != NSNotFound) {
        query = [base substringFromIndex: queryInBase.location + 1];
        base = [base substringToIndex: queryInBase.location];
    }

    BOOL changed = NO;
    if (query != nil) {
        NSString *redactedQuery = [self redactFormString: query keys: keys];
        if (![redactedQuery isEqualToString: query]) {
            changed = YES;
            query = redactedQuery;
        }
    }
    if (fragment != nil && [fragment containsString: @"="]) {
        NSString *redactedFragment = [self redactFormString: fragment keys: keys];
        if (![redactedFragment isEqualToString: fragment]) {
            changed = YES;
            fragment = redactedFragment;
        }
    }
    if (!changed) {
        return url;
    }
    NSMutableString *rebuilt = [NSMutableString stringWithString: base];
    if (query.length > 0) {
        [rebuilt appendFormat: @"?%@", query];
    }
    if (fragment.length > 0) {
        [rebuilt appendFormat: @"#%@", fragment];
    }
    return rebuilt;
}

@end

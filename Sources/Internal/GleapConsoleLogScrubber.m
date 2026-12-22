//
//  GleapConsoleLogScrubber.m
//  Gleap
//
//  A port of the console scrubber every Gleap SDK shares: the same expressions, applied in the same
//  order, so a log line reads the same in every dashboard. No lookbehind, linear time. Swift prints an
//  optional as Optional("..."): the wrapper stays, the value in its quotes is masked.
//

#import "GleapConsoleLogScrubber.h"

static NSString *const kGleapRedacted = @"[REDACTED]";

GLEAP_INTERNAL
@interface GleapConsoleScrubRule : NSObject
@property (nonatomic, strong) NSRegularExpression *expression;
/// nil: the match is key, separator and value; the value is masked and its quotes kept.
@property (nonatomic, copy, nullable) NSString *replacementTemplate;
@end

@implementation GleapConsoleScrubRule

+ (instancetype)ruleWithPattern:(NSString *)pattern
                        options:(NSRegularExpressionOptions)options
                       template:(nullable NSString *)replacementTemplate {
    GleapConsoleScrubRule *rule = [[GleapConsoleScrubRule alloc] init];
    rule.expression = [NSRegularExpression regularExpressionWithPattern:pattern options:options error:nil];
    rule.replacementTemplate = replacementTemplate;
    return rule;
}

@end

@implementation GleapConsoleLogScrubber

+ (NSArray<GleapConsoleScrubRule *> *)rules {
    static NSArray<GleapConsoleScrubRule *> *rules = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        rules = @[
            [GleapConsoleScrubRule
                ruleWithPattern:@"-----BEGIN [A-Z ]*PRIVATE KEY-----[\\s\\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|$)"
                        options:0
                       template:@"[REDACTED]"],
            [GleapConsoleScrubRule ruleWithPattern:@"(://)[^\\s/?#@\"'\\\\]+@" options:0 template:@"$1***@"],
            [GleapConsoleScrubRule
                ruleWithPattern:@"([?&#](?:token|access_token|id_token|refresh_token|api_key|apikey|password|secret|"
                                @"jwt|x-amz-security-token|x-amz-signature|sig)=)[^&#\\s\"'<>\\\\]+"
                        options:NSRegularExpressionCaseInsensitive
                       template:@"$1[REDACTED]"],
            [GleapConsoleScrubRule
                ruleWithPattern:@"(authorization|cookie)(\\\\?[\"']?\\s*[:=]\\s*(?:Optional\\((?=\\\\?[\"']))?)"
                                @"(?!\\\\?[\"']?(?:undefined|null|true|"
                                @"false|nil|none|nan)\\b)(\"(?:\\\\.|[^\"\\\\\\r\\n])*\"?|'(?:\\\\.|[^'\\\\\\r\\n])*'?|"
                                @"\\\\\"[^\"\\\\\\r\\n]*(?:\\\\\")?|\\[[^\\]\\r\\n]*\\]?|[^\\r\\n\"'}\\]\\[\\\\]+)"
                        options:NSRegularExpressionCaseInsensitive
                       template:nil],
            [GleapConsoleScrubRule
                ruleWithPattern:
                    @"(api[_-]?key|api[_-]?token|access[_-]?token|id[_-]?token|refresh[_-]?token|auth[_-]?token|"
                    @"session[_-]?token|csrf[_-]?token|xsrf[_-]?token|security[_-]?token|client[_-]?secret|private[_-]?"
                    @"key|gleap-hash|gleap-grant|x-file-session|passwd|password|secret)"
                    @"(\\\\?[\"']?\\s*[:=]\\s*(?:Optional\\((?=\\\\?[\"']))?)(?!"
                    @"\\\\?[\"']?(?:undefined|null|true|false|nil|none|nan)\\b)(\"(?:\\\\.|[^\"\\\\\\r\\n])*\"?|'(?:"
                    @"\\\\.|[^'\\\\\\r\\n])*'?|\\\\\"[^\"\\\\\\r\\n]*(?:\\\\\")?|[^\\s\"'&,;}\\])\\[{\\\\]+)"
                        options:NSRegularExpressionCaseInsensitive
                       template:nil],
            // "token" alone also names parser tokens and counts, and "Failed to get token: IOException"
            // is no credential: its value is masked from 6 characters with a digit, in quotes also from
            // 16 characters without one. An address stays readable.
            [GleapConsoleScrubRule
                ruleWithPattern:
                    @"((?:^|[^A-Za-z0-9_-])token)(\\\\?[\"']?\\s*[:=]\\s*(?:Optional\\((?=\\\\?[\"']))?)"
                    @"(?!\\\\?[\"']?(?:undefined|null|true|"
                    @"false|nil|none|nan)\\b)(?!\\\\?[\"']?https?://)(?=\\\\?[\"'][A-Za-z0-9._~+/=:|%-]{16}|"
                    @"\\\\?[\"']?(?=[A-Za-z0-9._~+/=:|%-]{6})[A-Za-z0-9._~+/=:|%-]{0,63}[0-9])(\"(?:\\\\.|[^\"\\\\"
                    @"\\r\\n])*\"?|'(?:\\\\.|[^'\\\\\\r\\n])*'?|\\\\\"[^\"\\\\\\r\\n]*(?:\\\\\")?|[^\\s\"'&,;}"
                    @"\\])\\[{\\\\]+)"
                        options:NSRegularExpressionCaseInsensitive
                       template:nil],
            [GleapConsoleScrubRule
                ruleWithPattern:@"(^|[^A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{4,}\\.eyJ[A-Za-z0-9_-]{4,}(?:\\.[A-Za-z0-9_-]*)?"
                        options:0
                       template:@"$1[REDACTED]"],
            [GleapConsoleScrubRule ruleWithPattern:@"\\b(Bearer|bearer|BEARER|Basic|basic|BASIC)(\\s+)(?=[A-Za-z.+/"
                                                   @"~-]*(?:[0-9_=]|[a-z][A-Z]))[A-Za-z0-9._~+/=-]{8,}"
                                           options:0
                                          template:@"$1$2[REDACTED]"],
        ];
    });
    return rules;
}

+ (NSString *)scrubLogText:(NSString *)text {
    if (![text isKindOfClass:[NSString class]]) {
        return @"";
    }
    NSString *result = (NSString *_Nonnull)text;
    for (GleapConsoleScrubRule *rule in [self rules]) {
        if (rule.expression == nil) {
            continue;
        }
        NSRange range = NSMakeRange(0, result.length);
        if (rule.replacementTemplate != nil) {
            result = [rule.expression stringByReplacingMatchesInString:result
                                                               options:0
                                                                 range:range
                                                          withTemplate:(NSString *_Nonnull)rule.replacementTemplate];
        } else {
            result = [self maskValuesOf:rule.expression inString:result];
        }
    }
    return result;
}

// Key and separator stay; the value becomes [REDACTED] inside the quotes it had.
+ (NSString *)maskValuesOf:(NSRegularExpression *)expression inString:(NSString *)string {
    NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:string
                                                                   options:0
                                                                     range:NSMakeRange(0, string.length)];
    if (matches.count == 0) {
        return string;
    }
    NSMutableString *masked = [string mutableCopy];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        NSRange valueRange = [match rangeAtIndex:3];
        if (valueRange.location == NSNotFound) {
            continue;
        }
        NSString *value = [string substringWithRange:valueRange];
        NSString *quote = @"";
        if ([value hasPrefix:@"\\\""]) {
            quote = @"\\\"";
        } else if ([value hasPrefix:@"\""] || [value hasPrefix:@"'"]) {
            quote = [value substringToIndex:1];
        }
        [masked replaceCharactersInRange:valueRange
                              withString:[NSString stringWithFormat:@"%@%@%@", quote, kGleapRedacted, quote]];
    }
    return masked;
}

@end

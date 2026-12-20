//
//  GleapConsoleLogScrubber.m
//  Gleap
//

#import "GleapConsoleLogScrubber.h"

@implementation GleapConsoleLogScrubber

+ (NSString *)scrubLine:(NSString *)line {
    if (![line isKindOfClass:[NSString class]] || line.length == 0) {
        return @"";
    }

    static NSRegularExpression *authSchemeRegex = nil;
    static NSRegularExpression *jwtRegex = nil;
    static NSRegularExpression *headerRegex = nil;
    static NSRegularExpression *keyValueRegex = nil;
    static NSRegularExpression *jsonSecretRegex = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        authSchemeRegex =
            [NSRegularExpression regularExpressionWithPattern:@"\\b(Bearer|Basic)\\s+[A-Za-z0-9\\-._~+/]+=*"
                                                      options:NSRegularExpressionCaseInsensitive
                                                        error:nil];
        jwtRegex = [NSRegularExpression
            regularExpressionWithPattern:@"\\beyJ[A-Za-z0-9_-]{8,}\\.eyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\b"
                                 options:0
                                   error:nil];
        headerRegex = [NSRegularExpression
            regularExpressionWithPattern:@"\\b(Authorization|Proxy-Authorization|Cookie|Set-Cookie|X-Api-Key|X-Auth-"
                                         @"Token|X-Access-Token|Gleap-Grant|Gleap-Hash)(\\s*:\\s*)([^\\r\\n,;]+)"
                                 options:NSRegularExpressionCaseInsensitive
                                   error:nil];
        keyValueRegex =
            [NSRegularExpression regularExpressionWithPattern:
                                     @"\\b(api[_-]?key|access[_-]?token|refresh[_-]?token|id[_-]?token|password|passwd|"
                                     @"secret|client[_-]?secret|private[_-]?key)(\\s*=\\s*)([^\\s&;,\"'\\)\\]]+)"
                                                      options:NSRegularExpressionCaseInsensitive
                                                        error:nil];
        jsonSecretRegex = [NSRegularExpression
            regularExpressionWithPattern:
                @"\"(api[_-]?key|access[_-]?token|refresh[_-]?token|id[_-]?token|password|passwd|secret|client[_-]?"
                @"secret|private[_-]?key|authorization)\"(\\s*:\\s*)\"(?:[^\"\\\\]|\\\\.)*\""
                                 options:NSRegularExpressionCaseInsensitive
                                   error:nil];
    });

    NSString *result = line;
    if (jwtRegex != nil && [result containsString:@"eyJ"]) {
        result = [jwtRegex stringByReplacingMatchesInString:result
                                                    options:0
                                                      range:NSMakeRange(0, result.length)
                                               withTemplate:@"[REDACTED_JWT]"];
    }
    if (authSchemeRegex != nil) {
        result = [authSchemeRegex stringByReplacingMatchesInString:result
                                                           options:0
                                                             range:NSMakeRange(0, result.length)
                                                      withTemplate:@"$1 [REDACTED]"];
    }
    if (headerRegex != nil && [result containsString:@":"]) {
        result = [headerRegex stringByReplacingMatchesInString:result
                                                       options:0
                                                         range:NSMakeRange(0, result.length)
                                                  withTemplate:@"$1$2[REDACTED]"];
    }
    if (jsonSecretRegex != nil && [result containsString:@"\""] && [result containsString:@":"]) {
        result = [jsonSecretRegex stringByReplacingMatchesInString:result
                                                           options:0
                                                             range:NSMakeRange(0, result.length)
                                                      withTemplate:@"\"$1\"$2\"[REDACTED]\""];
    }
    if (keyValueRegex != nil && [result containsString:@"="]) {
        result = [keyValueRegex stringByReplacingMatchesInString:result
                                                         options:0
                                                           range:NSMakeRange(0, result.length)
                                                    withTemplate:@"$1$2[REDACTED]"];
    }
    return result;
}

@end

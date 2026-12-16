//
//  GleapNotificationReplyButtons.m
//  Gleap
//

#import "GleapNotificationReplyButtons.h"
#import "GleapAPIClient.h"

GleapNotificationButtonAction const GleapNotificationButtonActionReply = @"reply";
GleapNotificationButtonAction const GleapNotificationButtonActionWorkflow = @"workflow";
GleapNotificationButtonAction const GleapNotificationButtonActionLink = @"link";
GleapNotificationButtonAction const GleapNotificationButtonActionClose = @"close";

static NSString *const kGleapNotificationAnswerPath = @"/v3/shared/outbound-buttons/answer";
static NSTimeInterval const kGleapNotificationAnswerTimeout = 8.0;
static NSUInteger const kGleapNotificationMaxButtons = 3;
static CGFloat const kGleapNotificationMessageLineHeight = 19.6;
static NSInteger const kGleapNotificationMessageMinLines = 2;
static NSInteger const kGleapNotificationMessageMaxLines = 15;

static BOOL GleapIsNonEmptyString(id _Nullable value) {
    return [value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0;
}

@implementation GleapNotificationReplyButtons

+ (NSArray<NSDictionary *> *)usableButtonsFromNotification:(NSDictionary *)notification {
    if (![notification isKindOfClass:[NSDictionary class]]) {
        return @[];
    }
    id data = [notification objectForKey:@"data"];
    id stored = [data isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)data objectForKey:@"buttons"] : nil;
    if (![stored isKindOfClass:[NSArray class]]) {
        return @[];
    }

    BOOL hasConversation = [self shareTokenOfNotification:notification] != nil;
    NSMutableArray<NSDictionary *> *usable = [NSMutableArray array];
    for (id entry in (NSArray *)stored) {
        if (usable.count >= kGleapNotificationMaxButtons) {
            break;
        }
        if (![entry isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSDictionary *button = entry;
        if (!GleapIsNonEmptyString([button objectForKey:@"id"]) ||
            !GleapIsNonEmptyString([button objectForKey:@"label"])) {
            continue;
        }
        id action = [button objectForKey:@"action"];
        if ([GleapNotificationButtonActionLink isEqual:action]) {
            if ([self isWebURL:[button objectForKey:@"url"]]) {
                [usable addObject:button];
            }
        } else if ([GleapNotificationButtonActionClose isEqual:action]) {
            [usable addObject:button];
        } else if ([self isAnsweredByServer:button]) {
            if (hasConversation) {
                [usable addObject:button];
            }
        }
    }
    return usable;
}

+ (BOOL)isWebURL:(id)value {
    if (!GleapIsNonEmptyString(value)) {
        return NO;
    }
    NSURL *url = [NSURL URLWithString:value];
    NSString *scheme = url.scheme.lowercaseString;
    return ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"]) && url.host.length > 0;
}

+ (BOOL)isAnsweredByServer:(NSDictionary *)button {
    id action = [button isKindOfClass:[NSDictionary class]] ? [button objectForKey:@"action"] : nil;
    return
        [GleapNotificationButtonActionReply isEqual:action] || [GleapNotificationButtonActionWorkflow isEqual:action];
}

+ (NSString *)shareTokenOfNotification:(NSDictionary *)notification {
    if (![notification isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    id data = [notification objectForKey:@"data"];
    id conversation =
        [data isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)data objectForKey:@"conversation"] : nil;
    id shareToken = [conversation isKindOfClass:[NSDictionary class]]
                        ? [(NSDictionary *)conversation objectForKey:@"shareToken"]
                        : nil;
    return GleapIsNonEmptyString(shareToken) ? shareToken : nil;
}

+ (NSString *)cardTextFromNotificationData:(NSDictionary *)data {
    if (![data isKindOfClass:[NSDictionary class]]) {
        return @"";
    }
    id fullText = [data objectForKey:@"fullText"];
    if (GleapIsNonEmptyString(fullText)) {
        return fullText;
    }
    id text = [data objectForKey:@"text"];
    return [text isKindOfClass:[NSString class]] ? text : @"";
}

+ (NSString *)newsPreviewFromNotificationData:(nullable NSDictionary *)data {
    if (![data isKindOfClass:[NSDictionary class]]) {
        return @"";
    }
    id preview = [data objectForKey:@"previewText"];
    if (![preview isKindOfClass:[NSString class]]) {
        return @"";
    }
    return [preview stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSInteger)messageLineLimitForAvailableHeight:(CGFloat)height {
    // A hair more than the quotient: 15 lines are 294 points, which divides to 14.999….
    NSInteger lines = (NSInteger)floor(height / kGleapNotificationMessageLineHeight + 0.001);
    return MAX(kGleapNotificationMessageMinLines, MIN(kGleapNotificationMessageMaxLines, lines));
}

+ (NSString *)initialsFromName:(NSString *)name {
    if (![name isKindOfClass:[NSString class]]) {
        return @"";
    }
    NSCharacterSet *alphanumerics = [NSCharacterSet alphanumericCharacterSet];
    NSMutableString *initials = [NSMutableString string];
    NSUInteger found = 0;
    for (NSString *word in
         [name componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]) {
        if (found >= 2) {
            break;
        }
        NSRange letter = [word rangeOfCharacterFromSet:alphanumerics];
        if (letter.location == NSNotFound) {
            continue;
        }
        // The whole character, so a letter with a combining mark stays one initial.
        [initials
            appendString:[word substringWithRange:[word rangeOfComposedCharacterSequenceAtIndex:letter.location]]];
        found++;
    }
    return [initials uppercaseString];
}

+ (BOOL)isAnswerSentAs:(nullable NSString *)sentAs stillForContact:(nullable NSString *)current {
    if (sentAs == nil || current == nil) {
        return sentAs == nil && current == nil;
    }
    NSString *contact = current;
    return [sentAs isEqualToString:contact];
}

+ (NSTimeInterval)answerTimeout {
    return kGleapNotificationAnswerTimeout;
}

+ (void)sendAnswerWithShareToken:(NSString *)shareToken
                        buttonId:(NSString *)buttonId
                      completion:(void (^)(void))completion {
    [self sendAnswerWithShareToken:shareToken
                          buttonId:buttonId
                           timeout:kGleapNotificationAnswerTimeout
                        completion:completion];
}

+ (void)sendAnswerWithShareToken:(NSString *)shareToken
                        buttonId:(NSString *)buttonId
                         timeout:(NSTimeInterval)timeout
                      completion:(void (^)(void))completion {
    // Settled on the main queue only, so the flag needs no lock.
    // The request's own timeout ends a late answer too; whichever comes second is dropped.
    __block BOOL settled = NO;
    void (^settle)(void) = ^{
        if (settled) {
            return;
        }
        settled = YES;
        completion();
    };

    NSMutableURLRequest *request = [GleapAPIClient JSONRequestWithMethod:@"POST"
                                                                    path:kGleapNotificationAnswerPath
                                                                identity:GleapRequestIdentityCurrentSession];
    request.timeoutInterval = timeout;
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{@"ticketShareToken" : shareToken, @"buttonId" : buttonId}
                                                   options:0
                                                     error:nil];
    if (body == nil) {
        dispatch_async(dispatch_get_main_queue(), settle);
        return;
    }
    request.HTTPBody = body;

    [GleapAPIClient sendRequest:request
                     completion:^(NSData *_Nullable data, NSURLResponse *_Nullable response, NSError *_Nullable error) {
                         settle();
                     }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), dispatch_get_main_queue(),
                   settle);
}

@end

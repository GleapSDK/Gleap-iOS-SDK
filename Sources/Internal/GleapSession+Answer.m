//
//  GleapSession+Answer.m
//  Gleap
//

#import "GleapSession+Answer.h"

// The value at `key` when it is a `kind`, else nil (null, missing or another type).
static id _Nullable GleapAnswerValue(NSDictionary *answer, NSString *key, Class kind) {
    id value = [answer objectForKey:key];
    return [value isKindOfClass:kind] ? value : nil;
}

@implementation GleapSession (Answer)

+ (nullable GleapSession *)sessionFromAnswer:(NSDictionary *)answer {
    NSString *gleapId = GleapAnswerValue(answer, @"gleapId", [NSString class]);
    NSString *gleapHash = GleapAnswerValue(answer, @"gleapHash", [NSString class]);
    if (gleapId == nil || gleapHash == nil) {
        return nil;
    }
    GleapSession *session = [[GleapSession alloc] init];
    session.gleapId = gleapId;
    session.gleapHash = gleapHash;
    session.userId = GleapAnswerValue(answer, @"userId", [NSString class]);
    session.email = GleapAnswerValue(answer, @"email", [NSString class]);
    session.phone = GleapAnswerValue(answer, @"phone", [NSString class]);
    session.name = GleapAnswerValue(answer, @"name", [NSString class]);
    session.value = GleapAnswerValue(answer, @"value", [NSNumber class]);
    session.lang = GleapAnswerValue(answer, @"lang", [NSString class]);
    session.companyId = GleapAnswerValue(answer, @"companyId", [NSString class]);
    session.companyName = GleapAnswerValue(answer, @"companyName", [NSString class]);
    session.avatar = GleapAnswerValue(answer, @"avatar", [NSString class]);
    session.sla = GleapAnswerValue(answer, @"sla", [NSNumber class]);
    session.plan = GleapAnswerValue(answer, @"plan", [NSString class]);
    session.customData = GleapAnswerValue(answer, @"customData", [NSDictionary class]);
    return session;
}

@end

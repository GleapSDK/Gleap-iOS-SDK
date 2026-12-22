//
//  GleapOutboundActions.m
//  Gleap
//

#import "GleapOutboundActions.h"
#import "GleapCore.h"

@implementation GleapOutboundActions

+ (BOOL)handlesAction:(NSString *)name {
    static NSSet *names = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = [NSSet setWithArray: @[@"start-conversation", @"open-url", @"show-form", @"show-survey",
                                       @"show-news-article", @"show-help-article", @"show-checklist"]];
    });
    return name != nil && [names containsObject: name];
}

+ (void)performAction:(NSString *)name data:(id)data {
    if (![name isKindOfClass: [NSString class]]) {
        return;
    }
    if ([name isEqualToString: @"open-url"]) {
        if ([data isKindOfClass: [NSString class]]) {
            [Gleap handleURL: (NSString *)data];
        }
        return;
    }
    // A button without further settings sends no data; a conversation, form or survey opens anyway.
    NSDictionary *dict = [data isKindOfClass: [NSDictionary class]] ? data : @{};
    if ([name isEqualToString: @"start-conversation"]) {
        id botId = dict[@"botId"];
        [Gleap startBot: [botId isKindOfClass: [NSString class]] ? botId : nil showBackButton: YES];
    } else if ([name isEqualToString: @"show-form"]) {
        id formId = dict[@"formId"];
        [Gleap startFeedbackFlow: [formId isKindOfClass: [NSString class]] ? formId : nil showBackButton: YES];
    } else if ([name isEqualToString: @"show-survey"]) {
        GleapSurveyFormat format = SURVEY;
        id surveyFormat = dict[@"surveyFormat"];
        if ([surveyFormat isKindOfClass: [NSString class]] && [surveyFormat isEqualToString: @"survey_full"]) {
            format = SURVEY_FULL;
        }
        id formId = dict[@"formId"];
        [Gleap showSurvey: [formId isKindOfClass: [NSString class]] ? formId : nil andFormat: format];
    } else if ([name isEqualToString: @"show-news-article"]) {
        id articleId = dict[@"articleId"];
        if ([articleId isKindOfClass: [NSString class]]) {
            [Gleap openNewsArticle: articleId andShowBackButton: NO];
        }
    } else if ([name isEqualToString: @"show-help-article"]) {
        id articleId = dict[@"articleId"];
        if ([articleId isKindOfClass: [NSString class]]) {
            [Gleap openHelpCenterArticle: articleId andShowBackButton: NO];
        }
    } else if ([name isEqualToString: @"show-checklist"]) {
        id checklistId = dict[@"checklistId"];
        if ([checklistId isKindOfClass: [NSString class]]) {
            [Gleap startChecklist: checklistId andShowBackButton: NO];
        }
    }
}

+ (void)notifyCustomAction:(id)action {
    if (action != nil && ![action isKindOfClass: [NSString class]]) {
        return;
    }
    id<GleapDelegate> delegate = Gleap.sharedInstance.delegate;
    if ([delegate respondsToSelector: @selector(customActionCalled:withShareToken:)]) {
        [delegate customActionCalled: action withShareToken: nil];
    } else if ([delegate respondsToSelector: @selector(customActionCalled:)]) {
        [delegate customActionCalled: action];
    }
}

@end

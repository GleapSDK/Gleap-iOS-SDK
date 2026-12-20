//
//  GleapURLHandler.m
//  Gleap
//

#import "GleapURLHandler.h"
#import "GleapCore.h"
#import "GleapUIHelper.h"
#import <SafariServices/SafariServices.h>

@implementation GleapURLHandler

+ (void)handleURL:(NSString *)url {
    if (![url isKindOfClass: [NSString class]] || url.length == 0) {
        return;
    }
    
    if ([[url lowercaseString] hasPrefix: @"gleap:"]) {
        [self handleGleapLink: url];
        return;
    }
    
    NSURL *parsedURL = [NSURL URLWithString: url];
    if (parsedURL == nil) {
        return;
    }
    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(openExternalLink:)]) {
        [Gleap.sharedInstance.delegate openExternalLink: parsedURL];
    } else {
        [self openURLExternally: parsedURL fromViewController: [GleapUIHelper getTopMostViewController]];
    }
}

+ (void)handleGleapLink:(NSString *)href {
    @try {
        NSArray *urlParts = [href componentsSeparatedByString:@"/"];
        if (urlParts.count < 3) {
            return;
        }
        NSString *type = urlParts[2];
        NSString *identifier = urlParts.count > 3 ? urlParts[3] : nil;

        if ([type isEqualToString:@"article"] && identifier.length > 0) {
            [Gleap openHelpCenterArticle: identifier andShowBackButton: YES];
        } else if ([type isEqualToString:@"collection"] && identifier.length > 0) {
            [Gleap openHelpCenterCollection: identifier andShowBackButton: YES];
        } else if ([type isEqualToString:@"survey"] && identifier.length > 0) {
            [Gleap showSurvey: identifier];
        } else if ([type isEqualToString:@"bot"] && identifier.length > 0) {
            [Gleap startBot: identifier showBackButton: YES];
        } else if ([type isEqualToString:@"flow"] && identifier.length > 0) {
            [Gleap startFeedbackFlow: identifier showBackButton: YES];
        } else if ([type isEqualToString:@"news"] && identifier.length > 0) {
            [Gleap openNewsArticle: identifier andShowBackButton: YES];
        } else if ([type isEqualToString:@"checklist"] && identifier.length > 0) {
            [Gleap startChecklist: identifier andShowBackButton: YES];
        } else if ([type isEqualToString:@"tour"]) {
            NSLog(@"Product tours are not available for the iOS SDK.");
        } else {
            NSLog(@"Invalid type provided in href: %@", href);
        }
    } @catch (NSException *exception) {
        NSLog(@"Failed to handle Gleap link: %@, with exception: %@", href, exception);
    }
}

+ (void)openURLExternally:(NSURL *)url fromViewController:(UIViewController *)presentingViewController {
    if (url == nil) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            NSString *scheme = [url.scheme lowercaseString];
            if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
#if TARGET_OS_MACCATALYST
                [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
#else
                if (presentingViewController != nil) {
                    SFSafariViewController *viewController = [[SFSafariViewController alloc] initWithURL: url];
                    viewController.modalPresentationStyle = UIModalPresentationFormSheet;
                    viewController.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
                    [presentingViewController presentViewController:viewController animated:YES completion:nil];
                } else {
                    [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
                }
#endif
            } else {
                if (![scheme isEqualToString:@"tel"] && ![scheme isEqualToString:@"mailto"] && ![scheme isEqualToString:@"sms"]) {
                    // Close Gleap when it's a deep link.
                    [Gleap close];
                }
                
                // Open deep link.
                if ([[UIApplication sharedApplication] canOpenURL: url]) {
                    [[UIApplication sharedApplication] openURL: url options:@{} completionHandler:nil];
                }
            }
        } @catch (id exp) {
            
        }
    });
}

@end

//
//  GleapUIHelper.m
//  
//
//  Created by Lukas Boehler on 27.05.22.
//

#import "GleapUIHelper.h"
#import "GleapWindowChecker.h"

@implementation GleapUIHelper

+ (NSString *)getTopMostViewControllerName {
    NSString *currentViewControllerName = @"NotSet";
    UIViewController *topViewController = [self getTopMostViewController];
    if (topViewController != nil) {
        if (topViewController.title != nil) {
            currentViewControllerName = topViewController.title;
        } else {
            currentViewControllerName = NSStringFromClass([topViewController class]);
        }
    }
    return currentViewControllerName;
}

/*
 Returns the UIColor for a given hex string.
 */
+ (UIColor *)colorFromHexString:(NSString *)hexString {
    if (![hexString isKindOfClass: [NSString class]]) {
        return [UIColor clearColor];
    }
    NSString *trimmed = [hexString stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        return [UIColor clearColor];
    }
    unsigned rgbValue = 0;
    NSScanner *scanner = [NSScanner scannerWithString: trimmed];
    if ([trimmed hasPrefix: @"#"]) {
        [scanner setScanLocation: 1]; // bypass '#' character
    }
    // Black when it is no hex color: a button or header must not disappear.
    [scanner scanHexInt: &rgbValue];
    return [UIColor colorWithRed:((rgbValue & 0xFF0000) >> 16)/255.0 green:((rgbValue & 0xFF00) >> 8)/255.0 blue:(rgbValue & 0xFF)/255.0 alpha:1.0];
}

+ (UIColor *)contrastColorFrom:(UIColor *)color {
    size_t count = CGColorGetNumberOfComponents(color.CGColor);
    const CGFloat *componentColors = CGColorGetComponents(color.CGColor);

    CGFloat darknessScore = 0;
    if (count == 2) {
        darknessScore = (((componentColors[0]*255) * 299) + ((componentColors[0]*255) * 587) + ((componentColors[0]*255) * 114)) / 1000;
    } else if (count == 4) {
        darknessScore = (((componentColors[0]*255) * 299) + ((componentColors[1]*255) * 587) + ((componentColors[2]*255) * 114)) / 1000;
    }

    if (darknessScore >= 125) {
        return [UIColor blackColor];
    }

    return [UIColor whiteColor];
}

/*
 Returns the top most view controller.
 */
+ (UIViewController *)getTopMostViewController {
    UIWindow *keyWindow = [GleapWindowChecker getKeyWindow];
    if (keyWindow == nil) {
        return nil;
    }

    return [self topViewControllerWith: keyWindow.rootViewController];
}

/*
 Returns the top most view controller.
 */
+ (UIViewController *)topViewControllerWith:(UIViewController *)rootViewController {
    if (rootViewController == nil) {
        return nil;
    }
    
    UIViewController *presentedViewController = rootViewController.presentedViewController;
    if (presentedViewController == nil) {
        if ([rootViewController isKindOfClass: [UINavigationController class]]) {
            UINavigationController *navController = (UINavigationController *)rootViewController;
            return [self topViewControllerWith: navController.viewControllers.lastObject];
        }
        
        if ([rootViewController isKindOfClass: [UITabBarController class]]) {
            UITabBarController *tabBarController = (UITabBarController *)rootViewController;
            return [self topViewControllerWith: tabBarController.selectedViewController];
        }
        
        return rootViewController;
    }
    return [self topViewControllerWith: presentedViewController];
}

/*
 ISO 8601 in UTC with milliseconds (2026-09-27T10:00:00.123Z), independent of the
 device's calendar, locale and 12/24-hour setting. A plain NSDateFormatter uses the
 user's calendar (Buddhist or Japanese years) and can inject AM/PM, which the server
 cannot parse and silently drops; without milliseconds, logs of the same second lose
 their order on the ticket timeline. NSISO8601DateFormatter is thread-safe, so one
 shared instance serves every log line.
 */
+ (NSString *)getJSStringForNSDate:(NSDate *)date {
    static NSISO8601DateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSISO8601DateFormatter alloc] init];
        formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        formatter.timeZone = [NSTimeZone timeZoneWithAbbreviation: @"UTC"];
    });
    return [formatter stringFromDate: date ?: [NSDate date]];
}

@end

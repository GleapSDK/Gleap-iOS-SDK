//
//  GleapOneSidedBar.m
//  Gleap
//

#import "GleapOneSidedBar.h"

@implementation GleapOneSidedBar

+ (BOOL)isOnOneSideOnlyWithInsets:(UIEdgeInsets)insets {
    return fabs(insets.left - insets.right) > 0.5;
}

@end

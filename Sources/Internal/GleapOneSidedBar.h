//
//  GleapOneSidedBar.h
//  Gleap
//
//  Tells a bar on one side of the screen from a notch. A foldable's status column insets one
//  horizontal edge of the safe area only, in any orientation; a notch in landscape insets both
//  edges alike, and the launcher may still sit at the edge on the side without the notch.
//

#import <UIKit/UIKit.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapOneSidedBar : NSObject

/// Whether the left and right insets of a safe area differ by more than half a point.
+ (BOOL)isOnOneSideOnlyWithInsets:(UIEdgeInsets)insets;

@end

NS_ASSUME_NONNULL_END

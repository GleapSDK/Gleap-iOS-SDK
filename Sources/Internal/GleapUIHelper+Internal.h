//
//  GleapUIHelper+Internal.h
//  Gleap
//

#import <UIKit/UIKit.h>
#import "GleapUIHelper.h"

NS_ASSUME_NONNULL_BEGIN

@interface GleapUIHelper (Internal)

/// Returns the top-most view controller in `scene`, or nil if the scene has no visible window.
+ (nullable UIViewController *)topViewControllerForScene:(nullable UIWindowScene *)scene;

@end

NS_ASSUME_NONNULL_END

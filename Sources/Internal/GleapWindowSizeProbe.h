//
//  GleapWindowSizeProbe.h
//  Gleap
//
//  Tells when the view it fills changes size: a rotation, a foldable opening or closing, a
//  window resized on iPad. The overlay draws its cards for one size and redraws them then.
//

#import <UIKit/UIKit.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapWindowSizeProbe : UIView

/// Called on the main queue after the probe's size changed; not for its first layout.
@property (nonatomic, copy, nullable) void (^onSizeChange)(void);

/// Adds a probe that fills `view`. It draws nothing and takes no touches.
+ (instancetype)probeFillingView:(UIView *)view;

@end

NS_ASSUME_NONNULL_END

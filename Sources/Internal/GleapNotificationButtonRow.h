//
//  GleapNotificationButtonRow.h
//  Gleap
//
//  The row of reply buttons under a chat message's notification card: pills in the widget
//  theme, wrapping to further lines, aligned to the launcher's side.
//

#import <UIKit/UIKit.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapNotificationButtonRow : UIView

/// Called on the main thread with the tapped button's dictionary while the row is enabled.
@property (nonatomic, copy, nullable) void (^onTap)(NSDictionary *button);

/// A row `width` points wide for `buttons` (from GleapNotificationReplyButtons), as high as its
/// lines need. `alignedLeft` puts the buttons on the left edge instead of the right; in a
/// right-to-left layout the first button sits on the right of its line.
- (instancetype)initWithButtons:(NSArray<NSDictionary *> *)buttons
                          width:(CGFloat)width
                    alignedLeft:(BOOL)alignedLeft
                    rightToLeft:(BOOL)rightToLeft;

- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Disables (and dims) every button, or enables them again.
- (void)setButtonsEnabled:(BOOL)enabled;

@end

NS_ASSUME_NONNULL_END

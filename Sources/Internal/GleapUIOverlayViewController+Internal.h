//
//  GleapUIOverlayViewController+Internal.h
//  Gleap
//
//  Private state of the overlay controller, shared with its notification stack category.
//

#import "GleapUIOverlayViewController.h"

@class GleapNotificationButtonRow;
@class GleapWindowSizeProbe;

// Headroom above the front card that keeps the peeking edges inside the
// container, and with them the floating close button.
static const CGFloat kGleapNotificationStackHeadroom = 17.0;

/**
 * The notifications container spans the whole stack (plus the headroom the
 * peeking cards need), so empty regions must hand touches back to the app,
 * and the close button — floating slightly outside the top corner — must
 * still be tappable.
 */
@interface GleapNotificationsContainerView : UIView

@property (nonatomic, weak) UIView *overhangingCloseButton;

@end

@interface GleapUIOverlayViewController ()

@property (nonatomic, assign) int lastNotificationCount;
@property (nonatomic, assign) BOOL stackExpanded;
@property (nonatomic, assign) NSUInteger lastRenderedNotificationCount;
@property (nonatomic, retain, nullable) NSString *lastRenderedFrontOutboundId;
@property (nonatomic, retain, nullable) NSLayoutConstraint *notificationsContainerHeightConstraint;
@property (nonatomic, retain, nullable) UIView *notificationsCloseButton;
@property (nonatomic, retain, nullable) GleapWindowSizeProbe *windowSizeProbe;

/// Draws the notification cards again from the current list, for the key window as it is now.
- (void)renderNotifications;

/// Shows or hides the chat button, the banner and the modal, as an animatable change of their alpha. The one place that
/// decides it: nothing shows while the widget is open, also while it is minimized for a capture.
- (void)updateOverlayAlphas;

@end

/// Stacking, expanding and animating the notification cards.
@interface GleapUIOverlayViewController (NotificationStack)
- (BOOL)isStackCollapsed;
- (void)applyStackLayoutForWidth:(CGFloat)width;
- (void)animateArrivalForWidth:(CGFloat)width;
- (void)setStackExpanded:(BOOL)expanded animated:(BOOL)animated;
/// Redraws the cards when `window` changes size (a rotation, a fold, a resized iPad window);
/// nil stops watching.
- (void)redrawNotificationsWhenWindowResizes:(nullable UIView *)window;
@end

NS_ASSUME_NONNULL_BEGIN

/// The reply buttons under a chat message's card.
@interface GleapUIOverlayViewController (NotificationButtons)
/// The reply buttons of a notification as a row `width` points wide, or nil without usable buttons.
- (nullable GleapNotificationButtonRow *)buttonRowForNotification:(NSDictionary *)notification width:(CGFloat)width;
/// How many lines of its message a card may show, so that the card and `row` under it stay on
/// screen above the launcher in `window`.
- (NSInteger)messageLineLimitInWindow:(UIView *)window aboveButtonRow:(nullable GleapNotificationButtonRow *)row;
/// The card with `row` 8pt under it, as one view the stack measures and moves; the card itself
/// without a row.
- (UIView *)notificationUnitWithCard:(UIView *)cardView buttonRow:(nullable GleapNotificationButtonRow *)row;
/// The height of a stacked view's card box, without its button row.
- (CGFloat)boxHeightOfNotificationView:(UIView *)view;
/// Lets the buttons of a stacked view take taps, or not.
- (void)setButtonsOfNotificationView:(UIView *)view interactive:(BOOL)interactive;
/// Removes a notification's card (and the other cards of its conversation) from the overlay.
- (void)removeNotificationCard:(NSDictionary *)notification;
@end

NS_ASSUME_NONNULL_END

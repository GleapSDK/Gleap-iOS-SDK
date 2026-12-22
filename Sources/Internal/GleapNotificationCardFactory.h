//
//  GleapNotificationCardFactory.h
//  Gleap
//
//  Builds the in-app notification cards and their close button, themed like the
//  web widget's notifications.
//

#import <UIKit/UIKit.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapNotificationCardFactory : NSObject

/// A card for a notification (news, checklist or message), `width` points wide, or nil
/// without a loaded config.
+ (nullable UIView *)createNotificationViewFor:(NSDictionary *)notification andWith:(int)width;

/// Like createNotificationViewFor:andWith:, with a chat message's text ending in an ellipsis
/// after `messageLineLimit` lines.
+ (nullable UIView *)createNotificationViewFor:(NSDictionary *)notification
                                       andWith:(int)width
                              messageLineLimit:(NSInteger)messageLineLimit;

/// The card background of the project's widget theme.
+ (UIColor *)notificationBackgroundColor;

/// Whether the widget theme's background is dark (YIQ below 160).
+ (BOOL)notificationUsesDarkTheme;

/// Black on a light theme, white on a dark one.
+ (UIColor *)notificationContrastColor;

/// The project's border radius setting, 20 without one.
+ (CGFloat)notificationConfiguredBorderRadius;

/// Gives a layer the cards' soft shadow (y 4, blur 28).
+ (void)applyNotificationShadowToLayer:(CALayer *)layer;

/// The round close button that clears all notifications.
+ (UIView *)closeButtonWithTarget:(id)target action:(SEL)action;

@end

NS_ASSUME_NONNULL_END

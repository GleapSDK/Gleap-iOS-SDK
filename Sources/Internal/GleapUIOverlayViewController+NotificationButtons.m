//
//  GleapUIOverlayViewController+NotificationButtons.m
//  Gleap
//
//  The reply buttons under a chat message's notification card: the card and its button row
//  form one unit in the stack, and a tap on a button closes, follows a link or answers.
//

#import "Gleap.h"
#import "GleapConfigHelper.h"
#import "GleapNotificationButtonRow.h"
#import "GleapNotificationReplyButtons.h"
#import "GleapUIOverlayHelper.h"
#import "GleapUIOverlayViewController+Internal.h"
#import "GleapURLHandler.h"

// Between a card's box and its button row.
static CGFloat const kGleapNotificationButtonRowGap = 8.0;

@implementation GleapUIOverlayViewController (NotificationButtons)

- (UIView *)notificationUnitWithCard:(UIView *)cardView notification:(NSDictionary *)notification width:(CGFloat)width {
    NSArray<NSDictionary *> *buttons = [GleapNotificationReplyButtons usableButtonsFromNotification:notification];
    if (buttons.count == 0) {
        return cardView;
    }

    NSString *position = [GleapConfigHelper.sharedInstance.config objectForKey:@"feedbackButtonPosition"];
    BOOL leftLauncher =
        [position isKindOfClass:[NSString class]] &&
        ([position isEqualToString:@"BUTTON_CLASSIC_LEFT"] || [position isEqualToString:@"BOTTOM_LEFT"]);
    BOOL isRTL = [UIView userInterfaceLayoutDirectionForSemanticContentAttribute:self.notificationsContainerView
                                                                                     .semanticContentAttribute] ==
                 UIUserInterfaceLayoutDirectionRightToLeft;
    // The row ends on the launcher's side; a right-to-left layout mirrors that, as the web widget's flex row does.
    BOOL alignedLeft = leftLauncher != isRTL;

    GleapNotificationButtonRow *row = [[GleapNotificationButtonRow alloc] initWithButtons:buttons
                                                                                    width:width
                                                                              alignedLeft:alignedLeft
                                                                              rightToLeft:isRTL];
    CGFloat cardHeight = cardView.frame.size.height;
    row.frame = CGRectMake(0, cardHeight + kGleapNotificationButtonRowGap, width, row.frame.size.height);

    UIView *unitView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, CGRectGetMaxY(row.frame))];
    unitView.backgroundColor = [UIColor clearColor];
    unitView.clipsToBounds = NO;
    cardView.frame = CGRectMake(0, 0, cardView.frame.size.width, cardHeight);
    [unitView addSubview:cardView];
    [unitView addSubview:row];

    __weak typeof(self) weakSelf = self;
    __weak GleapNotificationButtonRow *weakRow = row;
    row.onTap = ^(NSDictionary *button) {
        [weakSelf notificationButtonTapped:button notification:notification row:weakRow];
    };
    return unitView;
}

- (nullable GleapNotificationButtonRow *)buttonRowOfNotificationView:(UIView *)view {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:[GleapNotificationButtonRow class]]) {
            return (GleapNotificationButtonRow *)subview;
        }
    }
    return nil;
}

- (void)setButtonsOfNotificationView:(UIView *)view interactive:(BOOL)interactive {
    [self buttonRowOfNotificationView:view].userInteractionEnabled = interactive;
}

- (CGFloat)boxHeightOfNotificationView:(UIView *)view {
    GleapNotificationButtonRow *row = [self buttonRowOfNotificationView:view];
    if (row == nil) {
        return view.bounds.size.height;
    }
    return CGRectGetMinY(row.frame) - kGleapNotificationButtonRowGap;
}

- (void)notificationButtonTapped:(NSDictionary *)button
                    notification:(NSDictionary *)notification
                             row:(nullable GleapNotificationButtonRow *)row {
    id action = [button objectForKey:@"action"];
    if ([GleapNotificationButtonActionClose isEqual:action]) {
        [self removeNotificationCard:notification];
        return;
    }
    if ([GleapNotificationButtonActionLink isEqual:action]) {
        id url = [button objectForKey:@"url"];
        if ([url isKindOfClass:[NSString class]]) {
            [GleapURLHandler handleURL:url];
        }
        [self removeNotificationCard:notification];
        return;
    }

    NSString *shareToken = [GleapNotificationReplyButtons shareTokenOfNotification:notification];
    id buttonId = [button objectForKey:@"id"];
    if (shareToken == nil || ![buttonId isKindOfClass:[NSString class]]) {
        return;
    }
    [row setButtonsEnabled:NO];
    __weak typeof(self) weakSelf = self;
    // Opened also after a failed answer, so the contact can type it instead.
    [GleapNotificationReplyButtons sendAnswerWithShareToken:shareToken
                                                   buttonId:buttonId
                                                 completion:^{
                                                     [weakSelf removeNotificationCard:notification];
                                                     [Gleap openConversation:shareToken];
                                                 }];
}

// A conversation's card goes with every other card of that conversation, as a read
// conversation's do in the web widget; others go alone. The overlay redraws from the list.
- (void)removeNotificationCard:(NSDictionary *)notification {
    GleapUIOverlayHelper *overlayHelper = [GleapUIOverlayHelper sharedInstance];
    NSMutableArray *notifications = overlayHelper.notifications;
    NSString *shareToken = [GleapNotificationReplyButtons shareTokenOfNotification:notification];
    NSIndexSet *matches = [notifications indexesOfObjectsPassingTest:^BOOL(id entry, NSUInteger index, BOOL *stop) {
        if (entry == notification) {
            return YES;
        }
        NSString *entryToken = [GleapNotificationReplyButtons shareTokenOfNotification:entry];
        return shareToken != nil && [shareToken isEqualToString:entryToken];
    }];
    if (matches.count == 0) {
        return;
    }
    [notifications removeObjectsAtIndexes:matches];
    [self setNotifications:notifications];
}

@end

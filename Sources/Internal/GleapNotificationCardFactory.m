//
//  GleapNotificationCardFactory.m
//  Gleap
//

#import "GleapNotificationCardFactory.h"
#import "GleapConfigHelper.h"
#import "GleapSessionHelper.h"
#import "GleapTranslationHelper.h"
#import "GleapUIHelper.h"
#import "GleapNotificationReplyButtons.h"

@implementation GleapNotificationCardFactory

#pragma mark - Theming

// The widget theme drives the notification look — the same colors the web
// widget derives in injectStyledCSS, so a dark-themed project gets dark cards
// on every platform, independent of the OS appearance.

+ (UIColor *)notificationBackgroundColor {
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    NSString *backgroundColor = [config objectForKey: @"backgroundColor"];
    if (backgroundColor == nil || backgroundColor.length == 0) {
        backgroundColor = @"#ffffff";
    }
    return [GleapUIHelper colorFromHexString: backgroundColor];
}

// YIQ >= 160 reads as a light background — the same threshold the web
// widget's calculateContrast uses.
+ (BOOL)notificationUsesDarkTheme {
    UIColor *backgroundColor = [GleapNotificationCardFactory notificationBackgroundColor];
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [backgroundColor getRed: &red green: &green blue: &blue alpha: &alpha];
    CGFloat yiq = ((red * 255.0 * 299.0) + (green * 255.0 * 587.0) + (blue * 255.0 * 114.0)) / 1000.0;
    return yiq < 160.0;
}

+ (UIColor *)notificationContrastColor {
    return [GleapNotificationCardFactory notificationUsesDarkTheme] ? [UIColor whiteColor] : [UIColor blackColor];
}

// Shifts every channel by `amount` (0-255 scale), clamped — mirrors the web
// widget's calculateShadeColor, which derives the muted text color from the
// background.
+ (UIColor *)shadeOfNotificationBackground:(CGFloat)amount {
    UIColor *backgroundColor = [GleapNotificationCardFactory notificationBackgroundColor];
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [backgroundColor getRed: &red green: &green blue: &blue alpha: &alpha];
    CGFloat shift = amount / 255.0;
    return [UIColor colorWithRed: MAX(0.0, MIN(1.0, red + shift))
                           green: MAX(0.0, MIN(1.0, green + shift))
                            blue: MAX(0.0, MIN(1.0, blue + shift))
                           alpha: 1.0];
}

+ (UIColor *)notificationSubTextColor {
    if ([GleapNotificationCardFactory notificationUsesDarkTheme]) {
        return [GleapNotificationCardFactory shadeOfNotificationBackground: 100.0];
    }
    return [GleapNotificationCardFactory shadeOfNotificationBackground: -120.0];
}

// A drop shadow alone cannot separate a dark card from a dark page, so the
// card also carries a hairline in the direction the theme needs.
+ (UIColor *)notificationHairlineColor {
    if ([GleapNotificationCardFactory notificationUsesDarkTheme]) {
        return [UIColor colorWithWhite: 1.0 alpha: 0.1];
    }
    return [UIColor colorWithWhite: 0.0 alpha: 0.1];
}

// One soft shadow (y 4, blur 28) on every card and reply button.
+ (void)applyNotificationShadowToLayer:(CALayer *)layer {
    layer.shadowColor = [UIColor colorWithRed: 9.0 / 255.0 green: 14.0 / 255.0 blue: 21.0 / 255.0 alpha: 1.0].CGColor;
    layer.shadowOffset = CGSizeMake(0.0, 4.0);
    layer.shadowRadius = 14.0;
    layer.shadowOpacity = 0.08;
}

+ (CGFloat)notificationConfiguredBorderRadius {
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    id borderRadius = config != nil ? [config objectForKey: @"borderRadius"] : nil;
    if ([borderRadius isKindOfClass: [NSNumber class]] || [borderRadius isKindOfClass: [NSString class]]) {
        return [borderRadius floatValue];
    }
    return 20.0;
}

// The card corner radius: the project's border radius itself.
+ (CGFloat)notificationContainerRadius {
    return round([GleapNotificationCardFactory notificationConfiguredBorderRadius]);
}

// The bot's avatar is a rounded rectangle rather than a circle — the same
// shape the dashboard and the messenger give it. Derived from the project's
// radius so a squared-off widget theme keeps squared-off marks; 7pt at the
// default 20 on the 32pt notification avatar.
+ (CGFloat)notificationBotAvatarRadiusForSize:(CGFloat)size {
    CGFloat formItemRadius = round([GleapNotificationCardFactory notificationConfiguredBorderRadius] * 0.4);
    return MAX(2.0, round((formItemRadius * size) / 36.0));
}

#pragma mark - Relative time

/**
 * "now" / "5 minutes ago" label for a notification's age, localized by the
 * system through NSRelativeDateTimeFormatter. Returns nil whenever a truthful
 * label can't be produced (no timestamp, an unparsable one, or an OS without
 * the formatter), so callers drop the label instead of printing a placeholder.
 *
 * The age is taken from sendAt rather than createdAt: a scheduled outbound is
 * written to the database long before it is delivered, and its creation time
 * would surface as an hours-old message the user just received.
 */
+ (NSString *)relativeTimeLabelForNotification:(NSDictionary *)notification {
    @try {
        id timestamp = [notification objectForKey: @"sendAt"];
        if (timestamp == nil || ![timestamp isKindOfClass: [NSString class]] || [timestamp length] == 0) {
            timestamp = [notification objectForKey: @"createdAt"];
        }
        if (timestamp == nil || ![timestamp isKindOfClass: [NSString class]] || [timestamp length] == 0) {
            return nil;
        }

        NSISO8601DateFormatter *isoFormatter = [[NSISO8601DateFormatter alloc] init];
        isoFormatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        NSDate *date = [isoFormatter dateFromString: timestamp];
        if (date == nil) {
            isoFormatter.formatOptions = NSISO8601DateFormatWithInternetDateTime;
            date = [isoFormatter dateFromString: timestamp];
        }
        if (date == nil) {
            return nil;
        }

        NSRelativeDateTimeFormatter *formatter = [[NSRelativeDateTimeFormatter alloc] init];
        formatter.dateTimeStyle = NSRelativeDateTimeFormatterStyleNamed;

        // The widget's language override, falling back to the device locale.
        NSString *language = GleapTranslationHelper.sharedInstance.language;
        if (language != nil && language.length > 0) {
            NSLocale *locale = [NSLocale localeWithLocaleIdentifier: language];
            if (locale != nil) {
                formatter.locale = locale;
            }
        }

        // Clamped at 0: a notification scheduled a few seconds ahead (or a
        // client clock running behind the server's) must never read as
        // "in 1 minute". Under a minute collapses to "now" rather than
        // ticking "9 seconds ago".
        NSTimeInterval seconds = MIN(0.0, [date timeIntervalSinceNow]);
        if (seconds > -60.0) {
            seconds = 0.0;
        }
        return [formatter localizedStringFromTimeInterval: seconds];
    } @catch (id exp) {}

    return nil;
}

+ (UIView *)closeButtonWithTarget:(id)target action:(SEL)action {
    UIColor *backgroundColor = [GleapNotificationCardFactory notificationBackgroundColor];
    UIColor *crossColor = [GleapNotificationCardFactory notificationContrastColor];

    UIView *closeButton = [[UIView alloc] initWithFrame: CGRectMake(0, 0, 26, 26)];
    closeButton.layer.cornerRadius = 13.0;
    closeButton.layer.shadowRadius  = 4.0;
    closeButton.layer.shadowColor   = [UIColor blackColor].CGColor;
    closeButton.layer.shadowOffset  = CGSizeMake(0.0f, 2.0f);
    closeButton.layer.shadowOpacity = 0.18;
    closeButton.autoresizesSubviews = NO;
    closeButton.backgroundColor = backgroundColor;

    UITapGestureRecognizer *clearNotificationsGesture =
      [[UITapGestureRecognizer alloc] initWithTarget:target
                                              action:action];
    [closeButton addGestureRecognizer: clearNotificationsGesture];

    UIView * crossLeft = [[UIView alloc] initWithFrame: CGRectMake(0, 0, 11.0, 1.5)];
    crossLeft.backgroundColor = crossColor;
    crossLeft.center = CGPointMake(13.0, 13.0);
    crossLeft.autoresizingMask = UIViewAutoresizingNone;
    crossLeft.layer.cornerRadius = 0.75;
    crossLeft.transform = CGAffineTransformMakeRotation(45 * -1 * M_PI/180);
    [closeButton addSubview: crossLeft];

    UIView * crossRight = [[UIView alloc] initWithFrame: CGRectMake(0, 0, 11.0, 1.5)];
    crossRight.backgroundColor = crossColor;
    crossRight.center = CGPointMake(13.0, 13.0);
    crossRight.autoresizingMask = UIViewAutoresizingNone;
    crossRight.layer.cornerRadius = 0.75;
    crossRight.transform = CGAffineTransformMakeRotation(45 * M_PI/180);
    [closeButton addSubview: crossRight];

    return closeButton;
}

// Every notification card shares one chrome: full container width, the
// project's border radius, a hairline border and one soft shadow. The wrapper
// carries the shadow (with an explicit path, being transparent), so the stack
// can mask it without touching the card.
+ (UIView *)styledCardWrapperWithCard:(UIView *)cardView {
    CGFloat containerRadius = [GleapNotificationCardFactory notificationContainerRadius];

    cardView.backgroundColor = [GleapNotificationCardFactory notificationBackgroundColor];
    cardView.layer.cornerRadius = containerRadius;
    cardView.layer.borderWidth = 1.0;
    cardView.layer.borderColor = [GleapNotificationCardFactory notificationHairlineColor].CGColor;
    cardView.layer.masksToBounds = NO;
    cardView.clipsToBounds = NO;

    UIView *wrapperView = [[UIView alloc] initWithFrame: cardView.frame];
    wrapperView.backgroundColor = [UIColor clearColor];
    [GleapNotificationCardFactory applyNotificationShadowToLayer: wrapperView.layer];
    wrapperView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect: cardView.bounds cornerRadius: containerRadius].CGPath;
    wrapperView.layer.masksToBounds = NO;
    wrapperView.clipsToBounds = NO;

    CGRect cardFrame = cardView.frame;
    cardFrame.origin = CGPointZero;
    cardView.frame = cardFrame;
    [wrapperView addSubview: cardView];

    return wrapperView;
}

// Sender avatar, or nil when there is no image to show. Teammates stay
// circular and the bot gets a rounded square — the same split the messenger
// makes. `isBot` is absent on payloads from servers that don't send it yet,
// which falls through to the teammate shape.
+ (UIImageView *)avatarViewForSender:(NSDictionary *)sender withFrame:(CGRect)frame {
    if (![sender isKindOfClass: [NSDictionary class]]) {
        return nil;
    }
    NSString *profileImageUrl = [sender objectForKey: @"profileImageUrl"];
    if (sender == nil || profileImageUrl == nil || ![profileImageUrl isKindOfClass: [NSString class]] || profileImageUrl.length == 0) {
        return nil;
    }

    BOOL isBot = [sender objectForKey: @"isBot"] != nil && [[sender objectForKey: @"isBot"] boolValue];

    UIImageView *avatarView = [[UIImageView alloc] initWithFrame: frame];
    avatarView.backgroundColor = [[GleapNotificationCardFactory notificationSubTextColor] colorWithAlphaComponent: 0.2];
    if (isBot) {
        avatarView.layer.cornerRadius = [GleapNotificationCardFactory notificationBotAvatarRadiusForSize: frame.size.width];
    } else {
        avatarView.layer.cornerRadius = frame.size.width / 2.0;
    }
    avatarView.contentMode = UIViewContentModeScaleAspectFill;
    avatarView.clipsToBounds = YES;

    dispatch_async(dispatch_get_global_queue(0,0), ^{
        NSData * data = [[NSData alloc] initWithContentsOfURL: [NSURL URLWithString: profileImageUrl]];
        if (data == nil) {
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (avatarView != nil) {
                avatarView.image = [UIImage imageWithData: data];
            }
        });
    });

    return avatarView;
}

// A sender without a picture: up to two initials in a tinted circle, or nil
// without a name to take them from.
+ (UIView *)initialsAvatarForSender:(NSDictionary *)sender withFrame:(CGRect)frame {
    id name = [sender isKindOfClass: [NSDictionary class]] ? [sender objectForKey: @"name"] : nil;
    NSString *initials = [GleapNotificationReplyButtons initialsFromName: [name isKindOfClass: [NSString class]] ? name : nil];
    if (initials.length == 0) {
        return nil;
    }
    BOOL isDark = [GleapNotificationCardFactory notificationUsesDarkTheme];
    UILabel *initialsLabel = [[UILabel alloc] initWithFrame: frame];
    initialsLabel.text = initials;
    initialsLabel.font = [UIFont systemFontOfSize: 13 weight: UIFontWeightMedium];
    initialsLabel.textAlignment = NSTextAlignmentCenter;
    initialsLabel.textColor = [GleapNotificationCardFactory notificationMessageTextColor];
    initialsLabel.backgroundColor = [GleapNotificationCardFactory shadeOfNotificationBackground: isDark ? 30.0 : -12.0];
    initialsLabel.layer.cornerRadius = frame.size.width / 2.0;
    initialsLabel.clipsToBounds = YES;
    initialsLabel.isAccessibilityElement = NO;
    return initialsLabel;
}

+ (UIColor *)notificationMessageTextColor {
    if ([GleapNotificationCardFactory notificationUsesDarkTheme]) {
        return [GleapNotificationCardFactory notificationContrastColor];
    }
    return [GleapUIHelper colorFromHexString: @"#14161A"];
}

+ (UIColor *)notificationMetaTextColor {
    if ([GleapNotificationCardFactory notificationUsesDarkTheme]) {
        return [GleapNotificationCardFactory notificationSubTextColor];
    }
    return [GleapUIHelper colorFromHexString: @"#6C6F74"];
}

#pragma mark - Message card

// Text on the cards' 19.6pt line, as high as its lines need; past `lineLimit` lines it ends
// on a whole line with an ellipsis.
+ (UILabel *)wrappedLabelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color width:(CGFloat)width lineLimit:(NSInteger)lineLimit {
    NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
    paragraphStyle.minimumLineHeight = 19.6;
    paragraphStyle.maximumLineHeight = 19.6;
    paragraphStyle.lineBreakMode = NSLineBreakByWordWrapping;

    UILabel *label = [[UILabel alloc] init];
    label.attributedText = [[NSAttributedString alloc] initWithString: text attributes: @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: color,
        NSParagraphStyleAttributeName: paragraphStyle,
    }];
    label.numberOfLines = lineLimit;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.frame = CGRectMake(0, 0, width, ceil([label sizeThatFits: CGSizeMake(width, CGFLOAT_MAX)].height));
    return label;
}

// The message as written, line breaks kept, in 14pt. A very long one ends after `lineLimit`
// lines; the conversation has the rest.
+ (UIView *)messageTextViewWithText:(NSString *)text width:(CGFloat)width lineLimit:(NSInteger)lineLimit {
    return [self wrappedLabelWithText: text
                                 font: [UIFont systemFontOfSize: 14]
                                color: [GleapNotificationCardFactory notificationMessageTextColor]
                                width: width
                            lineLimit: lineLimit];
}

// The "Sender • 2 days ago" line under the message, or nil without either half.
// The sender may truncate; the time never does.
+ (UIView *)metaLineForNotification:(NSDictionary *)notification sender:(NSDictionary *)sender width:(CGFloat)width {
    id senderValue = [sender isKindOfClass: [NSDictionary class]] ? [sender objectForKey: @"name"] : nil;
    NSString *senderName = [senderValue isKindOfClass: [NSString class]] && [senderValue length] > 0 ? senderValue : nil;
    NSString *timeText = [GleapNotificationCardFactory relativeTimeLabelForNotification: notification];
    if (timeText.length == 0) {
        timeText = nil;
    }
    if (senderName == nil && timeText == nil) {
        return nil;
    }

    CGFloat height = 18.0;
    UIFont *metaFont = [UIFont systemFontOfSize: 13];
    UIColor *metaColor = [GleapNotificationCardFactory notificationMetaTextColor];
    UIView *metaView = [[UIView alloc] initWithFrame: CGRectMake(0, 0, width, height)];

    // Sender, dot and time are three labels: a right-to-left app mirrors their
    // frames, and the dot stays between the two whatever script each is in.
    UILabel * (^metaLabel)(NSString *) = ^UILabel *(NSString *text) {
        UILabel *label = [[UILabel alloc] init];
        label.text = text;
        label.font = metaFont;
        label.textColor = metaColor;
        return label;
    };
    CGFloat (^widthOf)(UILabel *) = ^CGFloat(UILabel *label) {
        return ceil([label sizeThatFits: CGSizeMake(CGFLOAT_MAX, height)].width);
    };
    CGFloat dotGap = 4.0;
    UILabel *timeLabel = timeText != nil ? metaLabel(timeText) : nil;
    UILabel *dotLabel = senderName != nil && timeText != nil ? metaLabel(@"•") : nil;
    CGFloat timeWidth = timeLabel != nil ? MIN(widthOf(timeLabel), width) : 0.0;
    CGFloat dotWidth = dotLabel != nil ? widthOf(dotLabel) + (dotGap * 2.0) : 0.0;

    CGFloat x = 0;
    if (senderName != nil) {
        UILabel *senderLabel = metaLabel(senderName);
        senderLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        CGFloat senderWidth = MAX(0, MIN(widthOf(senderLabel), width - dotWidth - timeWidth));
        senderLabel.frame = CGRectMake(0, 0, senderWidth, height);
        [metaView addSubview: senderLabel];
        x = senderWidth;
    }
    if (dotLabel != nil) {
        dotLabel.frame = CGRectMake(x + dotGap, 0, dotWidth - (dotGap * 2.0), height);
        [metaView addSubview: dotLabel];
        x += dotWidth;
    }
    if (timeLabel != nil) {
        timeLabel.frame = CGRectMake(x, 0, timeWidth, height);
        [metaView addSubview: timeLabel];
    }
    [self mirrorSubviewsForRightToLeftIn: metaView];
    return metaView;
}

// A chat message: the sender's picture (or initials) and the whole message
// with the sender line under it, in one card.
// The card is laid out with frames, left to right. In a right-to-left app the
// picture and the sender line belong on the other side: flip each frame once.
+ (void)mirrorSubviewsForRightToLeftIn:(UIView *)view {
    if ([UIView userInterfaceLayoutDirectionForSemanticContentAttribute: view.semanticContentAttribute] !=
        UIUserInterfaceLayoutDirectionRightToLeft) {
        return;
    }
    CGFloat width = view.bounds.size.width;
    for (UIView *subview in view.subviews) {
        CGRect frame = subview.frame;
        frame.origin.x = width - frame.origin.x - frame.size.width;
        subview.frame = frame;
    }
}

+ (UIView *)messageCardForNotification:(NSDictionary *)notification width:(CGFloat)width lineLimit:(NSInteger)lineLimit {
    id dataValue = [notification objectForKey: @"data"];
    NSDictionary *notificationData = [dataValue isKindOfClass: [NSDictionary class]] ? dataValue : nil;
    id senderValue = [notificationData objectForKey: @"sender"];
    NSDictionary *sender = [senderValue isKindOfClass: [NSDictionary class]] ? senderValue : nil;

    CGFloat paddingY = 12.0;
    CGFloat paddingX = 14.0;
    CGFloat avatarSize = 32.0;
    CGFloat avatarTop = paddingY + 5.0;

    CGRect avatarFrame = CGRectMake(paddingX, avatarTop, avatarSize, avatarSize);
    UIView *avatarView = [self avatarViewForSender: sender withFrame: avatarFrame];
    if (avatarView == nil) {
        avatarView = [self initialsAvatarForSender: sender withFrame: avatarFrame];
    }

    CGFloat bodyX = paddingX + (avatarView != nil ? avatarSize + 10.0 : 0.0);
    CGFloat bodyWidth = width - bodyX - paddingX;

    NSString *text = [GleapNotificationReplyButtons cardTextFromNotificationData: notificationData];
    NSString *userName = [[GleapSessionHelper sharedInstance] getSessionName];
    text = [text stringByReplacingOccurrencesOfString: @"{{name}}" withString: userName ?: @""];

    UIView *textView = [self messageTextViewWithText: text width: bodyWidth lineLimit: lineLimit];
    textView.frame = CGRectMake(bodyX, paddingY, bodyWidth, textView.frame.size.height);
    CGFloat bodyHeight = textView.frame.size.height;

    UIView *metaView = [self metaLineForNotification: notification sender: sender width: bodyWidth];
    if (metaView != nil) {
        metaView.frame = CGRectMake(bodyX, paddingY + bodyHeight + 3.0, bodyWidth, metaView.frame.size.height);
        bodyHeight += 3.0 + metaView.frame.size.height;
    }

    CGFloat avatarHeight = avatarView != nil ? 5.0 + avatarSize : 0.0;
    CGFloat cardHeight = paddingY + MAX(avatarHeight, bodyHeight) + paddingY;
    UIView *cardView = [[UIView alloc] initWithFrame: CGRectMake(0.0, 0.0, width, cardHeight)];
    if (avatarView != nil) {
        [cardView addSubview: avatarView];
    }
    [cardView addSubview: textView];
    if (metaView != nil) {
        [cardView addSubview: metaView];
    }
    [self mirrorSubviewsForRightToLeftIn: cardView];
    return [self styledCardWrapperWithCard: cardView];
}

// A news item, as the web widget draws it: the cover, the title on up to three lines and
// under it the article's preview on up to two, or without a preview the sender.
+ (UIView *)newsCardForNotificationData:(NSDictionary *)notificationData title:(NSString *)title width:(CGFloat)width {
    CGFloat padding = 14.0;
    CGFloat coverHeight = 155.0;
    CGFloat textWidth = width - (padding * 2.0);
    UIColor *subTextColor = [GleapNotificationCardFactory notificationSubTextColor];
    UIView *cardView = [[UIView alloc] initWithFrame: CGRectMake(0.0, 0.0, width, coverHeight)];

    // The cover image squares off against the card's rounded top corners.
    UIImageView *newsImageView = [[UIImageView alloc] initWithFrame: CGRectMake(0.0, 0.0, width, coverHeight)];
    newsImageView.backgroundColor = [subTextColor colorWithAlphaComponent: 0.2];
    newsImageView.layer.cornerRadius = [GleapNotificationCardFactory notificationContainerRadius];
    newsImageView.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMinXMinYCorner;
    newsImageView.contentMode = UIViewContentModeScaleAspectFill;
    newsImageView.clipsToBounds = YES;
    [cardView addSubview: newsImageView];

    id coverValue = [notificationData objectForKey: @"coverImageUrl"];
    NSURL *coverUrl = [coverValue isKindOfClass: [NSString class]] ? [NSURL URLWithString: coverValue] : nil;
    if (coverUrl != nil) {
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            NSData *data = [[NSData alloc] initWithContentsOfURL: coverUrl];
            if (data == nil) {
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                newsImageView.image = [UIImage imageWithData: data];
            });
        });
    }

    UILabel *titleLabel = [self wrappedLabelWithText: title
                                                font: [UIFont systemFontOfSize: 14 weight: UIFontWeightMedium]
                                               color: [GleapNotificationCardFactory notificationContrastColor]
                                               width: textWidth
                                           lineLimit: 3];
    titleLabel.frame = CGRectMake(padding, coverHeight + padding, textWidth, titleLabel.frame.size.height);
    [cardView addSubview: titleLabel];
    CGFloat bottom = CGRectGetMaxY(titleLabel.frame);

    NSString *preview = [GleapNotificationReplyButtons newsPreviewFromNotificationData: notificationData];
    NSDictionary *sender = [notificationData objectForKey: @"sender"];
    id senderName = [sender isKindOfClass: [NSDictionary class]] ? [sender objectForKey: @"name"] : nil;
    if (preview.length > 0) {
        UILabel *previewLabel = [self wrappedLabelWithText: preview font: [UIFont systemFontOfSize: 14] color: subTextColor width: textWidth lineLimit: 2];
        previewLabel.frame = CGRectMake(padding, bottom + 4.0, textWidth, previewLabel.frame.size.height);
        [cardView addSubview: previewLabel];
        bottom = CGRectGetMaxY(previewLabel.frame);
    } else if ([senderName isKindOfClass: [NSString class]]) {
        CGFloat senderRowY = bottom + 4.0;
        UIImageView *senderImageView = [self avatarViewForSender: sender withFrame: CGRectMake(padding, senderRowY, 20.0, 20.0)];
        CGFloat senderLabelX = padding;
        if (senderImageView != nil) {
            [cardView addSubview: senderImageView];
            senderLabelX += 20.0 + 8.0;
        }
        UILabel *senderLabel = [[UILabel alloc] initWithFrame: CGRectMake(senderLabelX, senderRowY, width - senderLabelX - padding, 20.0)];
        senderLabel.text = senderName;
        senderLabel.font = [UIFont systemFontOfSize: 13];
        senderLabel.textColor = subTextColor;
        senderLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [cardView addSubview: senderLabel];
        bottom = senderRowY + 20.0;
    }

    cardView.frame = CGRectMake(0.0, 0.0, width, bottom + padding);
    [self mirrorSubviewsForRightToLeftIn: cardView];
    return [self styledCardWrapperWithCard: cardView];
}

+ (UIView *)createNotificationViewFor:(NSDictionary *)notification andWith:(int)width {
    NSInteger wholeMessage = [GleapNotificationReplyButtons messageLineLimitForAvailableHeight: CGFLOAT_MAX];
    return [self createNotificationViewFor: notification andWith: width messageLineLimit: wholeMessage];
}

+ (UIView *)createNotificationViewFor:(NSDictionary *)notification andWith:(int)width messageLineLimit:(NSInteger)messageLineLimit {
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    if (config == nil) {
        return nil;
    }

    NSDictionary *notificationData = [notification objectForKey: @"data"];

    UIColor *contrastColor = [GleapNotificationCardFactory notificationContrastColor];
    UIColor *subTextColor = [GleapNotificationCardFactory notificationSubTextColor];

    NSString *userName = [[GleapSessionHelper sharedInstance] getSessionName];
    NSString *textContent = [notificationData objectForKey: @"text"];
    textContent = [textContent stringByReplacingOccurrencesOfString:@"{{name}}" withString: userName ?: @""];

    if ([[notificationData objectForKey: @"type"] isEqualToString: @"news"]) {
        return [self newsCardForNotificationData: notificationData title: textContent ?: @"" width: width];
    } else if ([[notificationData objectForKey: @"type"] isEqualToString: @"checklist"]) {
        CGFloat contentPadding = 16.0;

        UIView * cardView = [[UIView alloc] initWithFrame: CGRectMake(0.0, 0.0, width, 100.0)];

        UIFont *contentFont = [UIFont systemFontOfSize: 16 weight: UIFontWeightSemibold];
        UILabel *contentLabel = [[UILabel alloc] initWithFrame: CGRectMake(contentPadding, contentPadding, width - (contentPadding * 2.0), 18.0)];
        contentLabel.text = textContent;
        contentLabel.font = contentFont;
        contentLabel.adjustsFontSizeToFitWidth = NO;
        contentLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        contentLabel.numberOfLines = 1;
        contentLabel.textColor = contrastColor;
        [cardView addSubview: contentLabel];

        UILabel *nextStepLabel = [[UILabel alloc] initWithFrame: CGRectMake(contentPadding, 66.0, width - (contentPadding * 2.0), 18.0)];
        nextStepLabel.text = [notificationData objectForKey: @"nextStepTitle"];
        nextStepLabel.adjustsFontSizeToFitWidth = NO;
        nextStepLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        nextStepLabel.numberOfLines = 1;
        nextStepLabel.font = [UIFont systemFontOfSize: 14];
        nextStepLabel.textColor = subTextColor;
        [cardView addSubview: nextStepLabel];

        UIView *progressBarViewBG = [[UIView alloc] initWithFrame: CGRectMake(contentPadding, 46.0, width - (contentPadding * 2.0), 8.0)];
        progressBarViewBG.layer.cornerRadius = 4.0;
        progressBarViewBG.layer.masksToBounds = YES;
        progressBarViewBG.clipsToBounds = YES;
        progressBarViewBG.alpha = 0.15;
        progressBarViewBG.backgroundColor = contrastColor;
        [cardView addSubview: progressBarViewBG];

        int maxWidth = width - (contentPadding * 2.0);
        @try {
            NSNumber *currentStepNumber = [notificationData objectForKey:@"currentStep"];
            NSNumber *totalStepsNumber = [notificationData objectForKey:@"totalSteps"];

            if (currentStepNumber && totalStepsNumber) {
                double currentStep = [currentStepNumber doubleValue];
                double totalSteps = [totalStepsNumber doubleValue];

                double progress = currentStep / totalSteps;
                if (progress < 1.0) {
                    progress += 0.04;
                }
                maxWidth = maxWidth * progress;
            } else {
                maxWidth = maxWidth * 0.04;
            }

        } @catch (id exp) {
            maxWidth = maxWidth * 0.04;
        }

        UIView *progressBarView = [[UIView alloc] initWithFrame: CGRectMake(contentPadding, 46.0, maxWidth, 8.0)];
        progressBarView.layer.cornerRadius = 4.0;
        progressBarView.layer.masksToBounds = YES;
        progressBarView.clipsToBounds = YES;
        progressBarView.alpha = 1;
        NSString *mainColor = [config objectForKey: @"color"];
        if (mainColor != nil && mainColor.length > 0) {
            progressBarView.backgroundColor = [GleapUIHelper colorFromHexString: mainColor];
        } else {
            progressBarView.backgroundColor = contrastColor;
        }
        [cardView addSubview: progressBarView];

        return [self styledCardWrapperWithCard: cardView];
    } else {
        return [self messageCardForNotification: notification width: width lineLimit: messageLineLimit];
    }
}

@end

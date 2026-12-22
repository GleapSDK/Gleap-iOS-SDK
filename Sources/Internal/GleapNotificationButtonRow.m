//
//  GleapNotificationButtonRow.m
//  Gleap
//

#import "GleapNotificationButtonRow.h"
#import "GleapConfigHelper.h"
#import "GleapNotificationCardFactory.h"
#import "GleapUIHelper.h"

static CGFloat const kGleapNotificationButtonHeight = 36.0;
static CGFloat const kGleapNotificationButtonPadding = 14.0;
static CGFloat const kGleapNotificationButtonSpacing = 4.0;
static CGFloat const kGleapNotificationButtonLineSpacing = 8.0;

// YIQ brightness on a 0-255 scale, as the web widget's calculateContrast.
static CGFloat GleapColorBrightness(UIColor *color) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [color getRed:&red green:&green blue:&blue alpha:&alpha];
    return ((red * 255.0 * 299.0) + (green * 255.0 * 587.0) + (blue * 255.0 * 114.0)) / 1000.0;
}

// Every channel shifted by `amount` (0-255 scale), clamped.
static UIColor *GleapShadedColor(UIColor *color, CGFloat amount) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [color getRed:&red green:&green blue:&blue alpha:&alpha];
    CGFloat shift = amount / 255.0;
    return [UIColor colorWithRed:MAX(0.0, MIN(1.0, red + shift))
                           green:MAX(0.0, MIN(1.0, green + shift))
                            blue:MAX(0.0, MIN(1.0, blue + shift))
                           alpha:1.0];
}

@interface GleapNotificationButtonRow ()

@property (nonatomic, copy) NSArray<NSDictionary *> *buttons;
@property (nonatomic, copy) NSArray<UIButton *> *buttonViews;
@property (nonatomic, strong) UIColor *restingBackgroundColor;
@property (nonatomic, strong, nullable) UIColor *pressedBackgroundColor;

@end

@implementation GleapNotificationButtonRow

- (instancetype)initWithButtons:(NSArray<NSDictionary *> *)buttons
                          width:(CGFloat)width
                    alignedLeft:(BOOL)alignedLeft
                    rightToLeft:(BOOL)rightToLeft {
    self = [super initWithFrame:CGRectMake(0, 0, width, 0)];
    if (self) {
        _buttons = [buttons copy];
        _restingBackgroundColor = [GleapNotificationCardFactory notificationBackgroundColor];
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        NSMutableArray<UIButton *> *views = [NSMutableArray array];
        for (NSUInteger i = 0; i < buttons.count; i++) {
            UIButton *button = [self pillForButton:buttons[i] maxWidth:width];
            button.tag = (NSInteger)i;
            [views addObject:button];
            [self addSubview:button];
        }
        _buttonViews = [views copy];
        [self layoutPillsInWidth:width alignedLeft:alignedLeft rightToLeft:rightToLeft];
    }
    return self;
}

#pragma mark - Look

- (nullable UIColor *)primaryColor {
    id value = [GleapConfigHelper.sharedInstance.config objectForKey:@"color"];
    if (![value isKindOfClass:[NSString class]] || [(NSString *)value length] == 0) {
        return nil;
    }
    return [GleapUIHelper colorFromHexString:value];
}

// A dark brand colour doubles as the label's colour on a light card; a light
// one would not read there, so the theme's text colour takes over.
- (UIColor *)titleColorForPrimary:(nullable UIColor *)primaryColor {
    BOOL darkPrimary = primaryColor != nil && GleapColorBrightness(primaryColor) < 160.0;
    if (darkPrimary && ![GleapNotificationCardFactory notificationUsesDarkTheme]) {
        return GleapShadedColor(primaryColor, -60.0);
    }
    return [GleapNotificationCardFactory notificationContrastColor];
}

- (UIButton *)pillForButton:(NSDictionary *)button maxWidth:(CGFloat)maxWidth {
    BOOL isDark = [GleapNotificationCardFactory notificationUsesDarkTheme];
    UIColor *primaryColor = [self primaryColor];
    self.pressedBackgroundColor = primaryColor;

    UIButton *pill = [UIButton buttonWithType:UIButtonTypeCustom];
    NSString *label = [button objectForKey:@"label"];
    [pill setTitle:label forState:UIControlStateNormal];
    [pill setTitleColor:[self titleColorForPrimary:primaryColor] forState:UIControlStateNormal];
    if (primaryColor != nil) {
        UIColor *pressedTitle =
            GleapColorBrightness(primaryColor) < 160.0 ? [UIColor whiteColor] : [UIColor blackColor];
        [pill setTitleColor:pressedTitle forState:UIControlStateHighlighted];
    }
    pill.titleLabel.font = [UIFont systemFontOfSize:14];
    pill.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    pill.accessibilityLabel = label;

    CGFloat titleWidth =
        ceil([pill.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, kGleapNotificationButtonHeight)].width);
    CGFloat pillWidth = MIN(titleWidth + (kGleapNotificationButtonPadding * 2.0), maxWidth);
    pill.frame = CGRectMake(0, 0, pillWidth, kGleapNotificationButtonHeight);

    CGFloat radius = MIN(round([GleapNotificationCardFactory notificationConfiguredBorderRadius] * 1.05),
                         kGleapNotificationButtonHeight / 2.0);
    pill.backgroundColor = self.restingBackgroundColor;
    pill.layer.cornerRadius = radius;
    pill.layer.borderWidth = 1.0;
    pill.layer.borderColor =
        (isDark ? [UIColor colorWithWhite:1.0 alpha:0.1] : [UIColor colorWithWhite:0.0 alpha:0.07]).CGColor;
    [GleapNotificationCardFactory applyNotificationShadowToLayer:pill.layer];
    pill.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:pill.bounds cornerRadius:radius].CGPath;

    [pill addTarget:self
                  action:@selector(pillPressed:)
        forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [pill addTarget:self
                  action:@selector(pillReleased:)
        forControlEvents:UIControlEventTouchDragExit | UIControlEventTouchUpOutside | UIControlEventTouchCancel |
                         UIControlEventTouchUpInside];
    [pill addTarget:self action:@selector(pillTapped:) forControlEvents:UIControlEventTouchUpInside];
    return pill;
}

// Lines fill in order; each line sits on the launcher's side.
- (void)layoutPillsInWidth:(CGFloat)width alignedLeft:(BOOL)alignedLeft rightToLeft:(BOOL)rightToLeft {
    NSMutableArray<NSMutableArray<UIButton *> *> *lines = [NSMutableArray array];
    NSMutableArray<UIButton *> *line = nil;
    CGFloat lineWidth = 0;
    for (UIButton *pill in self.buttonViews) {
        CGFloat pillWidth = pill.frame.size.width;
        if (line == nil || lineWidth + kGleapNotificationButtonSpacing + pillWidth > width) {
            line = [NSMutableArray array];
            [lines addObject:line];
            lineWidth = pillWidth;
        } else {
            lineWidth += kGleapNotificationButtonSpacing + pillWidth;
        }
        [line addObject:pill];
    }

    CGFloat y = 0;
    for (NSArray<UIButton *> *pills in lines) {
        CGFloat used = -kGleapNotificationButtonSpacing;
        for (UIButton *pill in pills) {
            used += pill.frame.size.width + kGleapNotificationButtonSpacing;
        }
        CGFloat x = alignedLeft ? 0 : width - used;
        NSArray<UIButton *> *ordered = rightToLeft ? pills.reverseObjectEnumerator.allObjects : pills;
        for (UIButton *pill in ordered) {
            pill.frame = CGRectMake(x, y, pill.frame.size.width, kGleapNotificationButtonHeight);
            x += pill.frame.size.width + kGleapNotificationButtonSpacing;
        }
        y += kGleapNotificationButtonHeight + kGleapNotificationButtonLineSpacing;
    }
    CGFloat height = lines.count > 0 ? y - kGleapNotificationButtonLineSpacing : 0;
    self.frame = CGRectMake(self.frame.origin.x, self.frame.origin.y, width, height);
}

#pragma mark - Touches

- (void)pillPressed:(UIButton *)pill {
    if (self.pressedBackgroundColor != nil) {
        pill.backgroundColor = self.pressedBackgroundColor;
        pill.layer.borderColor = self.pressedBackgroundColor.CGColor;
    }
}

- (void)pillReleased:(UIButton *)pill {
    pill.backgroundColor = self.restingBackgroundColor;
    BOOL isDark = [GleapNotificationCardFactory notificationUsesDarkTheme];
    pill.layer.borderColor =
        (isDark ? [UIColor colorWithWhite:1.0 alpha:0.1] : [UIColor colorWithWhite:0.0 alpha:0.07]).CGColor;
}

- (void)pillTapped:(UIButton *)pill {
    NSInteger index = pill.tag;
    if (index < 0 || index >= (NSInteger)self.buttons.count || self.onTap == nil) {
        return;
    }
    self.onTap(self.buttons[(NSUInteger)index]);
}

- (void)setButtonsEnabled:(BOOL)enabled {
    for (UIButton *pill in self.buttonViews) {
        pill.enabled = enabled;
        pill.alpha = enabled ? 1.0 : 0.6;
    }
}

// The space between and beside the buttons belongs to the app.
- (nullable UIView *)hitTest:(CGPoint)point withEvent:(nullable UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}

@end

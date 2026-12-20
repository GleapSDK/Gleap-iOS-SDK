//
//  GleapFeedbackButton.m
//  
//
//  Created by Lukas Boehler on 09.09.22.
//

#import "GleapFeedbackButton.h"
#import "GleapConfigHelper.h"
#import "GleapUIOverlayHelper.h"
#import "GleapUIHelper.h"
#import "GleapWindowChecker.h"
#import "GleapOneSidedBar.h"
#import "Gleap.h"

static const double BUTTON_SIZE = 56.0;
static const float NOTIFICATION_BADGE_SIZE = 22.0;

@implementation GleapFeedbackButton

- (id)initWithFrame:(CGRect)aRect
{
    if ((self = [super initWithFrame:aRect])) {
        [self commonInit];
    }
    return self;
}

- (void)commonInit {
    @try {
        self.autoresizingMask = UIViewAutoresizingNone;
        self.hidden = YES;
        
        float padding = (BUTTON_SIZE - (BUTTON_SIZE * 0.64)) / 2.0;
        self.logoView = [[UIImageView alloc] initWithFrame: CGRectMake(padding, padding, BUTTON_SIZE - (padding * 2), BUTTON_SIZE - (padding * 2))];
        self.logoView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview: self.logoView];
        
        self.buttonTextLabel = [[UILabel alloc] initWithFrame: CGRectMake(0, 0, self.frame.size.width, self.frame.size.height)];
        self.buttonTextLabel.font = [UIFont systemFontOfSize: 15 weight: UIFontWeightMedium];
        self.buttonTextLabel.textColor = [UIColor whiteColor];
        [self addSubview: self.buttonTextLabel];
        
        self.tag = INT_MAX;
        
        self.notificationBadgeView = [[UIView alloc] initWithFrame: CGRectMake(self.frame.size.width - (NOTIFICATION_BADGE_SIZE - 5.0), -5.0, NOTIFICATION_BADGE_SIZE, NOTIFICATION_BADGE_SIZE)];
        self.notificationBadgeView.backgroundColor = [UIColor redColor];
        self.notificationBadgeView.layer.cornerRadius = NOTIFICATION_BADGE_SIZE / 2.0;
        self.notificationBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview: self.notificationBadgeView];
        self.notificationBadgeView.hidden = YES;
        
        [_notificationBadgeView.heightAnchor constraintEqualToConstant: NOTIFICATION_BADGE_SIZE].active = YES;
        [_notificationBadgeView.widthAnchor constraintEqualToConstant: NOTIFICATION_BADGE_SIZE].active = YES;
        [_notificationBadgeView.trailingAnchor constraintEqualToAnchor: self.trailingAnchor constant: 5.0].active = YES;
        [_notificationBadgeView.topAnchor constraintEqualToAnchor: self.topAnchor constant: -5.0].active = YES;
        
        self.notificationBadgeLabel = [[UILabel alloc] initWithFrame: CGRectMake(0, 0, NOTIFICATION_BADGE_SIZE, NOTIFICATION_BADGE_SIZE)];
        self.notificationBadgeLabel.font = [UIFont systemFontOfSize: 11 weight: UIFontWeightBold];
        self.notificationBadgeLabel.textColor = [UIColor whiteColor];
        self.notificationBadgeLabel.textAlignment = NSTextAlignmentCenter;
        [self.notificationBadgeView addSubview: self.notificationBadgeLabel];
        
        // Safe area constraints are built by setupClassicButton / setupModernButton once in a window
        // and adapt automatically to rotations, folds and window resizes.
    } @catch (NSException *exception) {}
}

- (void)setNotificationCount:(int)notificationCount {
    if (notificationCount > 0) {
        self.notificationBadgeView.hidden = NO;
        if (notificationCount > 9) {
            self.notificationBadgeLabel.text = @"9+";
        } else {
            self.notificationBadgeLabel.text = [NSString stringWithFormat:@"%d", notificationCount];
        }
    } else {
        self.notificationBadgeView.hidden = YES;
    }
}

- (void)updateVisibility {
    if (!self.initialized) {
        [self applyConfig];
    }
    
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    if (config == nil) {
        self.hidden = YES;
        return;
    }
    
    [self showButtonIfNeeded];
}

- (void)showButtonIfNeeded {
    if (![GleapUIOverlayHelper sharedInstance].showButton) {
        self.hidden = YES;
    } else {
        self.hidden = NO;
    }
}

- (void)applyConfig {
    UIApplicationState state = [[UIApplication sharedApplication] applicationState];
    if (state == UIApplicationStateBackground || state == UIApplicationStateInactive) {
        return;
    }
    
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    if (config == nil) {
        return;
    }
    
    // Already initialized.
    if (self.initialized) {
        return;
    }
    
    // Button initialized.
    self.initialized = YES;
    
    // Update the visibility.
    [self updateVisibility];
    
    self.layer.shadowRadius  = 6.0;
    self.layer.shadowColor   = [UIColor blackColor].CGColor;
    self.layer.shadowOffset  = CGSizeMake(0.0f, 0.0f);
    self.layer.shadowOpacity = 0.2;
    self.layer.masksToBounds = NO;
    self.clipsToBounds = NO;
    
    NSString *feedbackButtonPosition = [config objectForKey: @"feedbackButtonPosition"];
    NSString *buttonColor = [config objectForKey: @"buttonColor"];
    if (buttonColor != nil && buttonColor.length > 0) {
        self.backgroundColor = [GleapUIHelper colorFromHexString: buttonColor];
    } else {
        self.backgroundColor = [GleapUIHelper colorFromHexString: @"#485bff"];
    }
    
    if ([feedbackButtonPosition containsString: @"CLASSIC"]) {
        [self setupClassicButton];
    } else {
        [self setupModernButton];
    }
}

- (void)setupClassicButton {
    @try {
        NSDictionary *config = GleapConfigHelper.sharedInstance.config;
        if (config == nil) {
            self.hidden = YES;
            return;
        }
        
        if (_edgeConstraint != nil) {
            _edgeConstraint.active = NO;
            _edgeConstraint = nil;
        }
        
        if (_safeAreaConstraint != nil) {
            _safeAreaConstraint.active = NO;
            _safeAreaConstraint = nil;
        }
        
        self.transform = CGAffineTransformIdentity;
        self.notificationBadgeView.transform = CGAffineTransformIdentity;
        self.logoView.hidden = YES;
        
        NSString *widgetButtonText = [config objectForKey: @"widgetButtonText"];
        NSString *feedbackButtonPosition = [config objectForKey: @"feedbackButtonPosition"];
        
        self.buttonTextLabel.text = widgetButtonText;
        [self.buttonTextLabel setTextAlignment: NSTextAlignmentCenter];
        
        UIFont *feedbackButtonFont = [UIFont systemFontOfSize: 15 weight: UIFontWeightMedium];
        
        int buttonHeight = 42;
        CGSize frameSize = CGSizeMake(160, buttonHeight);
        CGRect feedbackButtonFrame = [widgetButtonText boundingRectWithSize:frameSize
                                               options:NSStringDrawingUsesLineFragmentOrigin
                                            attributes:@{ NSFontAttributeName: feedbackButtonFont }
                                               context:nil];
        int buttonWidth = feedbackButtonFrame.size.width + 40;
        
        // Find the perfect position.
        float rotation = -90;

        // Disable autoresizing masks to constraints conversion
        self.translatesAutoresizingMaskIntoConstraints = NO;
        
        // Auto layout constraints
        NSLayoutConstraint *heightConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:buttonHeight];
        NSLayoutConstraint *widthConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:buttonWidth];
        [self addConstraints:@[heightConstraint, widthConstraint]];

        UIView *container = self.superview;
        if (container == nil) {
            return;
        }
        UILayoutGuide *guide = container.safeAreaLayoutGuide;

        // Pin to the superview's safeAreaLayoutGuide so rotation, iPhone Duo folds,
        // iPad split view and Mac Catalyst resizes adapt live without idiom checks.
        if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_LEFT"]) {
            self.layer.anchorPoint = CGPointMake(0.5, 0.5);
            rotation = 90;

            [[self.centerYAnchor constraintEqualToAnchor: guide.centerYAnchor] setActive: YES];
            _safeAreaConstraint = [self.leadingAnchor constraintEqualToAnchor: guide.leadingAnchor constant: -(buttonHeight - 6)];
        } else if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_BOTTOM"]) {
            rotation = 0;
            self.layer.anchorPoint = CGPointMake(0, 0);

            _safeAreaConstraint = [self.bottomAnchor constraintEqualToAnchor: guide.bottomAnchor constant: -(buttonHeight / 2)];
            [[self.rightAnchor constraintEqualToAnchor: guide.rightAnchor constant: -((buttonWidth / 2) + 20)] setActive: YES];
        } else {
            self.layer.anchorPoint = CGPointMake(0.5, 0.5);

            [[self.centerYAnchor constraintEqualToAnchor: guide.centerYAnchor] setActive: YES];
            _safeAreaConstraint = [self.rightAnchor constraintEqualToAnchor: guide.rightAnchor constant: buttonHeight - 6];
        }
        _safeAreaConstraint.active = YES;

        [self updateAppearanceForSafeArea];
        
        // Update feedback text label frame.
        self.buttonTextLabel.frame = CGRectMake(16, 0, buttonWidth - 32, buttonHeight);
        
        self.transform = CGAffineTransformMakeRotation(rotation * M_PI/180);
    } @catch (NSException *exception) {
        
    }
}

- (void)updateAppearanceForSafeArea {
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    NSString *feedbackButtonPosition = [config objectForKey: @"feedbackButtonPosition"];
    if (![feedbackButtonPosition isKindOfClass: [NSString class]] || ![feedbackButtonPosition containsString: @"CLASSIC"]) {
        return;
    }

    UIEdgeInsets insets = self.superview != nil ? self.superview.safeAreaInsets : UIEdgeInsetsZero;
    BOOL edgeInsetPresent = NO;
    if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_LEFT"]) {
        edgeInsetPresent = insets.left > 0.5;
    } else if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_BOTTOM"]) {
        edgeInsetPresent = insets.bottom > 0.5;
    } else {
        edgeInsetPresent = insets.right > 0.5;
    }

    self.layer.cornerRadius = 8.0;
    if (edgeInsetPresent) {
        self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    } else {
        self.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMinXMinYCorner;
    }
}

- (void)setupModernButton {
    @try {
        NSDictionary *config = GleapConfigHelper.sharedInstance.config;
        if (config == nil) {
            self.hidden = YES;
            return;
        }
        
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = BUTTON_SIZE / 2.0;
        
        NSString *feedbackButtonPosition = [config objectForKey: @"feedbackButtonPosition"];
        
        NSString *buttonLogo = [config objectForKey: @"buttonLogo"];
        if (buttonLogo == nil || buttonLogo.length == 0) {
            buttonLogo = @"https://sdk.gleap.io/res/chatbubble.png";
        }
        if (![buttonLogo isEqualToString: self.currentButtonUrl]) {
            self.currentButtonUrl = buttonLogo;
            dispatch_async(dispatch_get_global_queue(0,0), ^{
                NSData * data = [[NSData alloc] initWithContentsOfURL: [NSURL URLWithString: buttonLogo]];
                if (data == nil) {
                    return;
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (self.logoView != nil) {
                        self.logoView.hidden = NO;
                        self.logoView.image = [UIImage imageWithData: data];
                        [self showButtonIfNeeded];
                    }
                });
            });
        }
        
        float buttonX = [[GleapConfigHelper sharedInstance] getButtonX];
        float buttonY = [[GleapConfigHelper sharedInstance] getButtonY];
        
        if (self.superview != nil) {
            UILayoutGuide *guide = self.superview.safeAreaLayoutGuide;
            NSLayoutConstraint *widthConstraint = [self.widthAnchor constraintEqualToConstant: BUTTON_SIZE];
            NSLayoutConstraint *heightConstraint = [self.heightAnchor constraintEqualToConstant: BUTTON_SIZE];

            if (_safeAreaConstraint != nil) {
                _safeAreaConstraint.active = NO;
            }
            if ([feedbackButtonPosition isEqualToString: @"BOTTOM_LEFT"]) {
                _safeAreaConstraint = [self.leadingAnchor constraintEqualToAnchor: guide.leadingAnchor constant: buttonX];
            } else {
                _safeAreaConstraint = [self.trailingAnchor constraintEqualToAnchor: guide.trailingAnchor constant: -buttonX];
            }

            NSLayoutConstraint *yConstraint = [self.bottomAnchor constraintEqualToAnchor: guide.bottomAnchor constant: -buttonY];
            [NSLayoutConstraint activateConstraints: @[yConstraint, widthConstraint, heightConstraint, _safeAreaConstraint]];
        }
    } @catch (NSException *exception) {
        
    }
}

// A fold, a rotation or a resized window can change safe area insets on any edge.
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self updateAppearanceForSafeArea];
}

@end

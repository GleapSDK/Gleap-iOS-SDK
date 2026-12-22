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
// What a screen reader calls the button when the project has no button text, as on the web.
static NSString * const kGleapDefaultButtonName = @"Open support chat";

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
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = kGleapDefaultButtonName;
        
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
        
        // The edge and safe area constraints are built by setupClassicButton / setupModernButton
        // once the button is in a window; until then there is nothing to switch on rotation.

        // Register for notification
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(orientationDidChange:) name:UIDeviceOrientationDidChangeNotification object:nil];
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
        self.accessibilityValue = self.notificationBadgeLabel.text;
    } else {
        self.notificationBadgeView.hidden = YES;
        self.accessibilityValue = nil;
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
    
    [self updateAccessibilityLabelWithButtonText: [config objectForKey: @"widgetButtonText"]];
    
    if ([feedbackButtonPosition containsString: @"CLASSIC"]) {
        [self setupClassicButton];
    } else {
        [self setupModernButton];
    }
}

- (void)updateAccessibilityLabelWithButtonText:(id)buttonText {
    NSString *name = [buttonText isKindOfClass: [NSString class]]
        ? [buttonText stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : @"";
    self.accessibilityLabel = name.length > 0 ? name : kGleapDefaultButtonName;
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

        UIWindow *window = [GleapWindowChecker getKeyWindow];

        // Set the auto layout constraints depending on the button position
        if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_LEFT"]) {
            self.layer.anchorPoint = CGPointMake(0.5, 0.5);
            rotation = 90;
            
            [window addConstraint: [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeCenterY relatedBy:NSLayoutRelationEqual toItem:window attribute:NSLayoutAttributeCenterY multiplier:1 constant: 0]];
            
            _edgeConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeLeading relatedBy:NSLayoutRelationEqual toItem:window attribute:NSLayoutAttributeLeading multiplier:1 constant: -(buttonHeight - 6)];
            
            UILayoutGuide *guide = window.safeAreaLayoutGuide;
            _safeAreaConstraint = [NSLayoutConstraint constraintWithItem: self attribute:NSLayoutAttributeLeading relatedBy:NSLayoutRelationEqual toItem: guide attribute:NSLayoutAttributeLeading multiplier:1 constant: -(buttonHeight - 6)];
        } else if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_BOTTOM"]) {
            rotation = 0;
            self.layer.anchorPoint = CGPointMake(0, 0);
            
            _edgeConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual toItem:window attribute:NSLayoutAttributeBottom multiplier:1 constant: -(buttonHeight / 2)];
            
            UILayoutGuide *guide = window.safeAreaLayoutGuide;
            
            _safeAreaConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual toItem:guide attribute:NSLayoutAttributeBottom multiplier:1 constant: -(buttonHeight / 2)];
            
            [window addConstraint: [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeRight relatedBy:NSLayoutRelationEqual toItem:guide attribute: NSLayoutAttributeRight multiplier:1 constant: -((buttonWidth / 2) + 20)]];
        } else {
            self.layer.anchorPoint = CGPointMake(0.5, 0.5);
            
            [window addConstraint: [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeCenterY relatedBy:NSLayoutRelationEqual toItem:window attribute:NSLayoutAttributeCenterY multiplier:1 constant: 0]];
            
            _edgeConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeRight relatedBy:NSLayoutRelationEqual toItem:window attribute:NSLayoutAttributeRight multiplier:1 constant: buttonHeight - 6];
            
            UILayoutGuide *guide = window.safeAreaLayoutGuide;
            _safeAreaConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeRight relatedBy:NSLayoutRelationEqual toItem:guide attribute: NSLayoutAttributeRight multiplier:1 constant: buttonHeight - 6];
        }
        
        [self updateConstraintsForOrientation];
        
        // Update feedback text label frame.
        self.buttonTextLabel.frame = CGRectMake(16, 0, buttonWidth - 32, buttonHeight);
        
        self.transform = CGAffineTransformMakeRotation(rotation * M_PI/180);
    } @catch (NSException *exception) {
        
    }
}

- (void)orientationDidChange:(NSNotification *)notification {
    @try {
        [self updateConstraintsForOrientation];
    } @catch (NSException *exception) {
        
    }
}

- (UIInterfaceOrientation)reliableInterfaceOrientation {
    return [GleapWindowChecker reliableInterfaceOrientation];
}

- (void)updateConstraintsForOrientation {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_sync(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf) {
                [strongSelf updateConstraintsForOrientation];
            }
        });
        return;
    }
    
    // Ensure that the application is active
    UIApplicationState state = [[UIApplication sharedApplication] applicationState];
    if (state == UIApplicationStateBackground || state == UIApplicationStateInactive) {
        return;
    }
    
    // Get the configuration safely
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    if (config == nil) {
        return;
    }
    
    NSString *feedbackButtonPosition = [config objectForKey:@"feedbackButtonPosition"];
    if (feedbackButtonPosition == nil) {
        return;
    }
    
    BOOL isClassicButton = [feedbackButtonPosition containsString:@"CLASSIC"];
    
    // Update layer properties safely
    if (isClassicButton) {
        self.layer.cornerRadius = 8.0;
        self.layer.maskedCorners = kCALayerMaxXMinYCorner | kCALayerMinXMinYCorner;
    }
    
    // Ensure constraints are valid
    if (!self.safeAreaConstraint || !self.edgeConstraint) {
        return;
    }
    
    if (!self.safeAreaConstraint.firstItem || !self.edgeConstraint.firstItem) {
        return;
    }
    
    BOOL shouldActivateSafeAreaConstraint = NO;
    BOOL shouldActivateEdgeConstraint = NO;
    
    @try {
        // Always pin iPad to edge.
        if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
            shouldActivateSafeAreaConstraint = NO;
            shouldActivateEdgeConstraint = YES;
        } else {
            UIInterfaceOrientation orientation = [self reliableInterfaceOrientation];
            if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_LEFT"]) {
                if (orientation == UIInterfaceOrientationLandscapeLeft) {
                    shouldActivateEdgeConstraint = NO;
                    shouldActivateSafeAreaConstraint = YES;
                    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
                } else {
                    shouldActivateSafeAreaConstraint = NO;
                    shouldActivateEdgeConstraint = YES;
                }
            } else if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_BOTTOM"]) {
                if (orientation == UIInterfaceOrientationPortrait) {
                    shouldActivateEdgeConstraint = NO;
                    shouldActivateSafeAreaConstraint = YES;
                    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
                } else {
                    shouldActivateSafeAreaConstraint = NO;
                    shouldActivateEdgeConstraint = YES;
                }
            } else if ([feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC"]) {
                if (orientation == UIInterfaceOrientationLandscapeRight) {
                    shouldActivateEdgeConstraint = NO;
                    shouldActivateSafeAreaConstraint = YES;
                    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
                } else {
                    shouldActivateSafeAreaConstraint = NO;
                    shouldActivateEdgeConstraint = YES;
                }
            } else if ([feedbackButtonPosition isEqualToString: @"BOTTOM_LEFT"]) {
                if (orientation == UIInterfaceOrientationLandscapeLeft) {
                    shouldActivateEdgeConstraint = NO;
                    shouldActivateSafeAreaConstraint = YES;
                } else {
                    shouldActivateSafeAreaConstraint = NO;
                    shouldActivateEdgeConstraint = YES;
                }
            } else {
                if (orientation == UIInterfaceOrientationLandscapeRight) {
                    shouldActivateEdgeConstraint = NO;
                    shouldActivateSafeAreaConstraint = YES;
                } else {
                    shouldActivateSafeAreaConstraint = NO;
                    shouldActivateEdgeConstraint = YES;
                }
            }
        }

        // A bar on one side of the screen is no notch: the button stays out of it in every
        // orientation, on iPad too. The classic bottom button moves along the bottom edge instead.
        UIEdgeInsets screenInsets = self.superview != nil ? self.superview.safeAreaInsets : UIEdgeInsetsZero;
        if (![feedbackButtonPosition isEqualToString: @"BUTTON_CLASSIC_BOTTOM"] && [GleapOneSidedBar isOnOneSideOnlyWithInsets: screenInsets]) {
            shouldActivateSafeAreaConstraint = YES;
            shouldActivateEdgeConstraint = NO;
        }

        NSMutableArray *toActivate = [NSMutableArray array];
        NSMutableArray *toDeactivate = [NSMutableArray array];
        
        if (shouldActivateSafeAreaConstraint) {
            [toActivate addObject: self.safeAreaConstraint];
        } else {
            [toDeactivate addObject: self.safeAreaConstraint];
        }
        
        if (shouldActivateEdgeConstraint) {
            [toActivate addObject: self.edgeConstraint];
        } else {
            [toDeactivate addObject: self.edgeConstraint];
        }
        
        // Deactivate constraints safely
        if (toDeactivate.count > 0) {
            [NSLayoutConstraint deactivateConstraints:toDeactivate];
        }
        
        // Activate constraints safely
        if (toActivate.count > 0) {
            [NSLayoutConstraint activateConstraints: toActivate];
        }
    } @catch (NSException *exception) {
        // Handle exceptions if necessary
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
            NSLayoutConstraint *yConstraint;
            NSLayoutConstraint *widthConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:BUTTON_SIZE];
            NSLayoutConstraint *heightConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual toItem:nil attribute:NSLayoutAttributeNotAnAttribute multiplier:1 constant:BUTTON_SIZE];
            
            UILayoutGuide *guide = self.superview.safeAreaLayoutGuide;
            
            if ([feedbackButtonPosition isEqualToString: @"BOTTOM_LEFT"]) {
                _edgeConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeLeading relatedBy:NSLayoutRelationEqual toItem: self.superview attribute:NSLayoutAttributeLeading multiplier:1 constant: buttonX];
                _safeAreaConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeLeading relatedBy:NSLayoutRelationEqual toItem:guide attribute:NSLayoutAttributeLeading multiplier:1 constant: buttonX];
            } else {
                _edgeConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeTrailing relatedBy:NSLayoutRelationEqual toItem: self.superview attribute:NSLayoutAttributeTrailing multiplier:1 constant: -buttonX];
                _safeAreaConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeTrailing relatedBy:NSLayoutRelationEqual toItem:guide attribute:NSLayoutAttributeTrailing multiplier:1 constant: -buttonX];
            }
            
            yConstraint = [NSLayoutConstraint constraintWithItem:self attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual toItem:guide attribute:NSLayoutAttributeBottom multiplier:1 constant: -buttonY];
            
            [NSLayoutConstraint activateConstraints:@[yConstraint, widthConstraint, heightConstraint]];
            
            [self updateConstraintsForOrientation];
        }
    } @catch (NSException *exception) {
        
    }
}

// A fold, a rotation or a resized window can move a bar to this side of the screen.
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self orientationDidChange: nil];
}

- (void)willMoveToSuperview:(UIView *)newSuperview {
    if (!newSuperview) {
        @try {
            [[NSNotificationCenter defaultCenter] removeObserver:self name:UIDeviceOrientationDidChangeNotification object:nil];
        } @catch (NSException *exception) {}
    }
    
    [super willMoveToSuperview:newSuperview];
}

- (void)dealloc {
    @try {
        [[NSNotificationCenter defaultCenter] removeObserver:self name:UIDeviceOrientationDidChangeNotification object:nil];
    } @catch (NSException *exception) {}
}

@end

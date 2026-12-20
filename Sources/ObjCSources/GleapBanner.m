//
//  GleapBanner.m
//  
//
//  Created by Lukas Boehler on 09.09.22.
//

#import "GleapBanner.h"
#import "GleapConfigHelper.h"
#import "GleapUIOverlayHelper.h"
#import "GleapUIHelper.h"
#import "GleapUIOverlayViewController.h"
#import "Gleap.h"
#import "GleapWebViewSupport.h"
#import "GleapOutboundActions.h"
#import <math.h>

// Last height the app was told about, so it only hears changes.
static CGFloat lastReportedBannerHeight = 0;

@interface GleapBanner ()
// The banner page has its data and the banner is shown (until it closes).
@property (nonatomic, assign) BOOL shown;
@end

@implementation GleapBanner

+ (CGFloat)currentBannerHeight {
    return lastReportedBannerHeight;
}

+ (void)reportBannerHeight:(CGFloat)height {
    if (fabs(height - lastReportedBannerHeight) < 0.5) {
        return;
    }
    lastReportedBannerHeight = height;

    id<GleapDelegate> delegate = Gleap.sharedInstance.delegate;
    if (delegate && [delegate respondsToSelector: @selector(bannerHeightChanged:)]) {
        [delegate bannerHeightChanged: height];
    }
}

- (id)initWithFrame:(CGRect)aRect
{
    if ((self = [super initWithFrame:aRect])) {
        self.alpha = 0;
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}

- (void)dealloc {
    [GleapWebViewSupport removeMessageHandlerNamed: @"gleapBannerCallback" fromWebView: _webView];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // Also catches the safe area changing, for example on rotation.
    [self reportHeight];
}

// The inline banner sits at the top of the window, so its height is what it covers.
- (void)reportHeight {
    if (!self.shown || self.superview == nil || [[self.bannerData valueForKeyPath: @"format"] isEqualToString: @"floating"]) {
        return;
    }
    [GleapBanner reportBannerHeight: self.frame.size.height];
}

- (void)setupWithData:(NSDictionary *)bannerData {
    self.bannerData = bannerData;
    
    self.layer.shadowRadius  = 6.0;
    self.layer.shadowColor   = [UIColor blackColor].CGColor;
    self.layer.shadowOffset  = CGSizeMake(0.0f, 0.0f);
    self.layer.shadowOpacity = 0.2;
    self.layer.masksToBounds = NO;
    self.clipsToBounds = NO;
    
    [self createWebView];
    
    NSString *format = [self.bannerData valueForKeyPath: @"format"];
    if ([format isEqualToString: @"floating"]) {
        self.backgroundColor = [UIColor clearColor];
        
        // Set rounded corners
        self.webView.layer.cornerRadius = 10.0f;
        self.webView.layer.masksToBounds = YES;
    } else {
        NSString *bannerColor = [bannerData valueForKeyPath: @"config.bannerColor"];
        if (bannerColor != nil && bannerColor.length > 0) {
            self.backgroundColor = [GleapUIHelper colorFromHexString: bannerColor];
        }
    }
}

- (void)createWebView {
    WKWebViewConfiguration *webConfig = [GleapWebViewSupport configurationWithMessageHandler: self name: @"gleapBannerCallback" allowsInlineMediaPlayback: YES];
    self.webView = [[WKWebView alloc] initWithFrame:self.frame configuration: webConfig];
    [GleapWebViewSupport makeWebViewTransparent: self.webView];
    [GleapWebViewSupport disableScrollingInWebView: self.webView];
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.allowsBackForwardNavigationGestures = NO;

    [self addSubview: self.webView];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    [self pinEdgesFrom: self.webView to: self];
    
    NSURLRequest * request = [NSURLRequest requestWithURL: [NSURL URLWithString: Gleap.sharedInstance.bannerUrl]];
    [self.webView loadRequest: request];
}

- (void)webView:(WKWebView *)webView
     requestMediaCapturePermissionForOrigin:(WKSecurityOrigin *)origin
     initiatedByFrame:(WKFrameInfo *)frame type:(WKMediaCaptureType)type
     decisionHandler:(void (^)(WKPermissionDecision decision))decisionHandler
{
    // The banner's own page gets camera and microphone without asking; any other origin (for
    // example an embedded third-party frame) gets the system prompt.
    decisionHandler([GleapWebViewSupport mediaCaptureDecisionForOrigin: origin pageURL: Gleap.sharedInstance.bannerUrl]);
}

- (void)sendMessageWithData:(NSDictionary *)data {
    [GleapWebViewSupport sendMessage: data toFunction: @"appMessage" inWebView: self.webView onlyOnPage: Gleap.sharedInstance.bannerUrl];
}

- (void)userContentController:(WKUserContentController*)userContentController didReceiveScriptMessage:(WKScriptMessage*)message
{
    if ([message.name isEqualToString: @"gleapBannerCallback"] && [GleapWebViewSupport isTrustedMessage: message forPageURL: Gleap.sharedInstance.bannerUrl] && [message.body isKindOfClass: [NSDictionary class]]) {
        NSDictionary *body = (NSDictionary *)message.body;
        NSString *name = [body[@"name"] isKindOfClass: [NSString class]] ? body[@"name"] : nil;
        id messageData = body[@"data"];
        
        if ([name isEqualToString: @"banner-loaded"]) {
            [self sendMessageWithData: @{
                @"name": @"banner-data",
                @"data": self.bannerData
            }];
        }
        
        if ([name isEqualToString: @"banner-data-set"]) {
            // Show banner.
            self.shown = YES;
            if ([[self.bannerData valueForKeyPath: @"format"] isEqualToString: @"floating"]) {
                [GleapBanner reportBannerHeight: 0];
            } else {
                [self layoutIfNeeded];
                [self reportHeight];
            }
            [UIView animateWithDuration:0.3f animations:^{
                self.alpha = 1.0;
            } completion:^(BOOL finished) {}];
        }
        
        if ([name isEqualToString: @"banner-height"] && [messageData isKindOfClass: [NSDictionary class]]) {
            // Update banner height.
            if (self.heightConstraint != nil && [messageData[@"height"] isKindOfClass: [NSNumber class]]) {
                self.heightConstraint.constant = [messageData[@"height"] floatValue];
                [self layoutIfNeeded];
            }
        }
        
        if ([name isEqualToString: @"banner-close"]) {
            // The app moves its content back up while the banner fades out.
            if (self.shown && self.uiOverlayViewController.banner == self) {
                [GleapBanner reportBannerHeight: 0];
            }
            self.shown = NO;
            [UIView animateWithDuration:0.3f animations:^{
                self.alpha = 0.0;
            } completion:^(BOOL finished) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self removeFromSuperview];
                    // Unless a newer banner has taken this one's place already.
                    if (self.uiOverlayViewController.banner == self) {
                        self.uiOverlayViewController.banner = nil;
                    }
                });
            }];
        }
        
        if ([name isEqualToString: @"start-custom-action"] && [messageData isKindOfClass: [NSDictionary class]]) {
            [GleapOutboundActions notifyCustomAction: [messageData objectForKey: @"action"]];
        }
        
        // Conversations, forms, surveys, articles, checklists and links.
        [GleapOutboundActions performAction: name data: messageData];
    }
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures {
    [GleapWebViewSupport presentURLInSafari: navigationAction.request.URL from: [GleapUIHelper getTopMostViewController]];
    return nil;
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    if (navigationAction.navigationType == WKNavigationTypeLinkActivated) {
        [GleapWebViewSupport openTappedLink: url from: [GleapUIHelper getTopMostViewController]];
        return decisionHandler(WKNavigationActionPolicyCancel);
    }

    if (navigationAction.targetFrame.isMainFrame && ![GleapWebViewSupport isURL: url sameOriginAsPageURL: Gleap.sharedInstance.bannerUrl]) {
        NSString *scheme = [url.scheme lowercaseString];
        if ([scheme isEqualToString: @"https"] || [scheme isEqualToString: @"http"] || [scheme isEqualToString: @"mailto"]) {
            [GleapWebViewSupport openTappedLink: url from: [GleapUIHelper getTopMostViewController]];
        }
        return decisionHandler(WKNavigationActionPolicyCancel);
    }
    
    return decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)pinEdgesFrom:(UIView *)subView to:(UIView *)parent {
    NSString *format = [self.bannerData valueForKeyPath: @"format"];
    CGFloat padding = [format isEqualToString: @"floating"] ? 10.0f : 0.f;
    
    UILayoutGuide *guide = parent.safeAreaLayoutGuide;
    [NSLayoutConstraint constraintWithItem:subView
                                 attribute:NSLayoutAttributeLeading
                                 relatedBy:NSLayoutRelationEqual
                                    toItem:guide
                                 attribute:NSLayoutAttributeLeading
                                multiplier:1.0
                                  constant:padding].active = YES;
    
    [NSLayoutConstraint constraintWithItem:subView
                                 attribute:NSLayoutAttributeTrailing
                                 relatedBy:NSLayoutRelationEqual
                                    toItem:guide
                                 attribute:NSLayoutAttributeTrailing
                                multiplier:1.0
                                  constant:-padding].active = YES;
    
    NSLayoutConstraint *bottom =[NSLayoutConstraint
                                 constraintWithItem: subView
                                 attribute: NSLayoutAttributeBottom
                                 relatedBy: NSLayoutRelationEqual
                                 toItem: parent
                                 attribute: NSLayoutAttributeBottom
                                 multiplier: 1.0f
                                 constant: 0.f];
    [parent addConstraint: bottom];
    
    UILayoutGuide *superviewGuide = self.superview.safeAreaLayoutGuide;
    [subView.topAnchor constraintEqualToAnchor:superviewGuide.topAnchor constant:padding].active = YES;
    
    NSLayoutConstraint *height = [NSLayoutConstraint
                                      constraintWithItem: subView
                                      attribute: NSLayoutAttributeHeight
                                      relatedBy: NSLayoutRelationEqual
                                      toItem: nil
                                      attribute: NSLayoutAttributeNotAnAttribute
                                      multiplier: 0
                                      constant: 70.f];
    [subView addConstraint: height];
    self.heightConstraint = height;
}


@end

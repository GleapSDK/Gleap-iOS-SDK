// GleapModal.m

#import "GleapModal.h"
#import "GleapConfigHelper.h"
#import "GleapUIHelper.h"
#import "GleapUIOverlayHelper.h"
#import "GleapUIOverlayViewController.h"
#import "Gleap.h"
#import "GleapWebViewSupport.h"
#import "GleapOutboundActions.h"
#import "GleapURLHandler.h"
#import <WebKit/WebKit.h>

@interface GleapModal ()
// Layout state; not part of the public header.
@property (nonatomic, strong, readwrite) NSLayoutConstraint *heightConstraint;
@property (nonatomic, strong, readwrite) NSLayoutConstraint *maxWidthConstraint;
// The web content scrolls its own body once it knows how much room it has (we
// send that as `maxHeight`), so it normally reports a height that already fits
// and this scroll view sits idle. It's the fallback for content that reports
// more than the cap anyway — an older web bundle, or a card that can't shrink.
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, weak) UIView *containerView;
@property (nonatomic, strong) NSLayoutConstraint *containerHeightConstraint;
@property (nonatomic, assign) CGFloat reportedContentHeight;
@property (nonatomic, assign) CGFloat lastSentMaxHeight;
@property (nonatomic, assign) BOOL webContentLoaded;
@end

@implementation GleapModal

- (void)dealloc {
    [GleapWebViewSupport removeMessageHandlerNamed: @"gleapModalCallback" fromWebView: _webView];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.alpha = 0;
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}

- (void)setupWithData:(NSDictionary *)modalData {
    self.modalData = modalData;

    // 1) Backdrop
    self.backdropView = [[UIView alloc] initWithFrame:self.bounds];
    self.backdropView.translatesAutoresizingMaskIntoConstraints = NO;
    self.backdropView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.5];
    [self addSubview:self.backdropView];
    [NSLayoutConstraint activateConstraints:@[
        [self.backdropView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.backdropView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.backdropView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.backdropView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]
    ]];
    UITapGestureRecognizer *tapRec = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleBackdropTap)];
    [self.backdropView addGestureRecognizer:tapRec];

    // 2) Container
    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.layer.cornerRadius = 20.0;
    container.layer.masksToBounds = YES;
    [self addSubview:container];
    self.containerView = container;
    [self updateContainerBackgroundColor];

    // Center the modal inside the safe area and cap width at 600pt (90% of safe width on narrower windows).
    UILayoutGuide *safeGuide = self.safeAreaLayoutGuide;
    NSLayoutConstraint *widthPercentConstraint = [container.widthAnchor constraintEqualToAnchor:safeGuide.widthAnchor multiplier:0.9];
    widthPercentConstraint.priority = UILayoutPriorityRequired - 1;

    self.maxWidthConstraint = [container.widthAnchor constraintLessThanOrEqualToConstant:600.0];
    self.maxWidthConstraint.priority = UILayoutPriorityRequired;

    [NSLayoutConstraint activateConstraints:@[
        [container.centerXAnchor constraintEqualToAnchor:safeGuide.centerXAnchor],
        [container.centerYAnchor constraintEqualToAnchor:safeGuide.centerYAnchor],
        widthPercentConstraint,
        self.maxWidthConstraint
    ]];

    NSLayoutConstraint *heightConstraint = [container.heightAnchor constraintLessThanOrEqualToAnchor:safeGuide.heightAnchor multiplier:0.9];
    heightConstraint.priority = UILayoutPriorityRequired - 1;
    heightConstraint.active = YES;

    // 3) WKWebView config
    WKWebViewConfiguration *config = [GleapWebViewSupport configurationWithMessageHandler: self name: @"gleapModalCallback" allowsInlineMediaPlayback: YES];
    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.scrollView.pinchGestureRecognizer.enabled = NO;
    self.webView.layer.cornerRadius = 20.0;
    self.webView.layer.masksToBounds = YES;
    // Disables the main frame's scroll view only — the card's own scroll region
    // still scrolls, and that's the one that should.
    [GleapWebViewSupport disableScrollingInWebView: self.webView];

    // 4) Scroll view + web view
    self.scrollView = [[UIScrollView alloc] init];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.showsVerticalScrollIndicator = YES;
    self.scrollView.showsHorizontalScrollIndicator = NO;
    self.scrollView.bounces = NO;
    self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [container addSubview:self.scrollView];
    [self.scrollView addSubview:self.webView];

    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:container.topAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [self.webView.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor],
        [self.webView.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor],
        [self.webView.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor],
        [self.webView.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor],
        // Width locked to the visible width → vertical scroll only.
        [self.webView.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor]
    ]];

    // Web view height = full content height (set by `modal-height`) → scroll content.
    self.heightConstraint = [self.webView.heightAnchor constraintEqualToConstant:0];
    self.heightConstraint.priority = UILayoutPriorityDefaultHigh;
    self.heightConstraint.active = YES;

    NSLayoutConstraint *minHeightConstraint = [self.webView.heightAnchor constraintGreaterThanOrEqualToConstant:100];
    minHeightConstraint.priority = UILayoutPriorityDefaultLow;
    minHeightConstraint.active = YES;

    // Visible window height (capped in layoutSubviews).
    self.containerHeightConstraint = [container.heightAnchor constraintEqualToConstant:0];
    self.containerHeightConstraint.priority = UILayoutPriorityDefaultHigh;
    self.containerHeightConstraint.active = YES;

    // 5) Load
    NSURLRequest *request = [NSURLRequest requestWithURL:
        [NSURL URLWithString:Gleap.sharedInstance.modalUrl]];
    [self.webView loadRequest:request];
}

// The card renders on the themed widget background (sent as backgroundColor in
// modal-data), so the container behind it matches it.
- (NSString *)modalBackgroundColor {
    NSString *backgroundColor = [GleapConfigHelper sharedInstance].config[@"backgroundColor"];
    return backgroundColor ?: @"#FFFFFF";
}

- (void)updateContainerBackgroundColor {
    self.containerView.backgroundColor = [GleapUIHelper colorFromHexString: [self modalBackgroundColor]];
}

- (void)sendModalData {
    // Also runs on a color scheme change.
    [self updateContainerBackgroundColor];

    if (!self.webContentLoaded) {
        return;
    }

    NSDictionary *flowConfig = [GleapConfigHelper sharedInstance].config;
    NSString *primaryColor = flowConfig[@"color"] ?: @"#485BFF";
    NSString *backgroundColor = [self modalBackgroundColor];
    NSMutableDictionary *payload = [[self.modalData objectForKey:@"config"] mutableCopy];
    payload[@"primaryColor"] = primaryColor;
    payload[@"backgroundColor"] = backgroundColor;

    // Tell the card how much room it has, so it scrolls its own content
    // instead of reporting a height we'd have to clip or scroll again.
    CGFloat maxHeight = [self maxContentHeight];
    if (maxHeight > 0) {
        payload[@"maxHeight"] = @(floor(maxHeight));
        self.lastSentMaxHeight = maxHeight;
    }

    [self sendMessageWithData:@{@"name":@"modal-data",@"data":payload}];
}

- (void)handleBackdropTap {
    BOOL showClose = self.modalData[@"config"][@"showCloseButton"]
        ? [self.modalData[@"config"][@"showCloseButton"] boolValue]
        : YES;
    if (showClose) {
        [self hideModal];
    }
}

- (void)sendMessageWithData:(NSDictionary *)data {
    [GleapWebViewSupport sendMessage: data toFunction: @"appMessage" inWebView: self.webView onlyOnPage: Gleap.sharedInstance.modalUrl];
}

- (void)userContentController:(WKUserContentController *)uC didReceiveScriptMessage:(WKScriptMessage *)message {
    @try {
        if (![message.name isEqualToString:@"gleapModalCallback"]) return;
        if (![GleapWebViewSupport isTrustedMessage: message forPageURL: Gleap.sharedInstance.modalUrl]) return;
        if (![message.body isKindOfClass:[NSDictionary class]]) return;
        NSDictionary *body = (NSDictionary *)message.body;
        NSString *name = [body[@"name"] isKindOfClass:[NSString class]] ? body[@"name"] : nil;
        id data = body[@"data"];
        
        if ([name isEqualToString:@"modal-loaded"]) {
            self.webContentLoaded = YES;
            [self sendModalData];
        }
        else if ([name isEqualToString:@"modal-height"] && [data isKindOfClass:[NSDictionary class]]) {
            NSNumber *h = [data[@"height"] isKindOfClass:[NSNumber class]] ? data[@"height"] : nil;
            if (h) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.reportedContentHeight = [h floatValue];
                    self.heightConstraint.constant = self.reportedContentHeight;
                    self.containerHeightConstraint.constant = [self cappedContainerHeight];
                    [UIView animateWithDuration:0.25 animations:^{
                        [self layoutIfNeeded];
                    }];
                    // New height = new content (e.g. next step) → show from the top.
                    [self.scrollView setContentOffset:CGPointZero animated:NO];
                });
            }
        }
        else if ([name isEqualToString:@"modal-close"]) {
            [self hideModal];
        }
        else if ([name isEqualToString:@"start-custom-action"]) {
            [self hideModal];
            if ([data isKindOfClass:[NSDictionary class]]) {
                [GleapOutboundActions notifyCustomAction: data[@"action"]];
            }
        } else if ([GleapOutboundActions handlesAction: name]) {
            // Conversations, forms, surveys, articles, checklists and links close the modal first.
            [self hideModal];
            [GleapOutboundActions performAction: name data: data];
        }
    } @catch (NSException * e) {
        NSLog(@"Modal action error, %@", e);
    }
}

- (void)hideModal {
    [UIView animateWithDuration:0.3 animations:^{
        self.alpha = 0.0;
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
        // Unless a newer modal has taken this one's place already.
        if (self.uiOverlayViewController.modal == self) {
            self.uiOverlayViewController.modal = nil;
        }
    }];
}

- (void)webView:(WKWebView *)webView
decidePolicyForNavigationAction:(WKNavigationAction *)navAction
decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler
{
    NSURL *url = navAction.request.URL;
    NSString *scheme = [url.scheme lowercaseString];
    if (navAction.navigationType == WKNavigationTypeLinkActivated) {
        if ([scheme isEqualToString:@"mailto"]) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        } else {
            [self openURLExternally:url];
        }
        decisionHandler(WKNavigationActionPolicyCancel);
    } else if (navAction.targetFrame.isMainFrame && ![GleapWebViewSupport isURL: url sameOriginAsPageURL: Gleap.sharedInstance.modalUrl]) {
        if ([scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"] || [scheme isEqualToString:@"mailto"]) {
            [self openURLExternally:url];
        }
        decisionHandler(WKNavigationActionPolicyCancel);
    } else {
        decisionHandler(WKNavigationActionPolicyAllow);
    }
}

- (void)openURLExternally:(NSURL *)url {
    // Like +[Gleap handleURL:]: SFSafariViewController only takes http(s) and threw for tel:,
    // sms: or app links, which crashed the app; those now open in the app that handles them.
    [GleapURLHandler openURLExternally: url fromViewController: [GleapUIHelper getTopMostViewController]];
}

// 5) Re-clamp on size/safe-area changes without mutating layout constraints
- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateHeightCapForAvailableSpace];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self updateHeightCapForAvailableSpace];
}

- (void)updateHeightCapForAvailableSpace {
    if (self.reportedContentHeight > 0) {
        CGFloat capped = [self cappedContainerHeight];
        if (fabs(self.containerHeightConstraint.constant - capped) >= 0.5) {
            self.containerHeightConstraint.constant = capped;
        }
    }
    [self sendMaxHeightIfChanged];
}

// How tall the card may be: 90% of the safe area height.
- (CGFloat)maxContentHeight {
    CGFloat safeH = CGRectGetHeight(self.safeAreaLayoutGuide.layoutFrame);
    CGFloat availableH = safeH > 0 ? safeH : CGRectGetHeight(self.bounds);
    return availableH * 0.9;
}

// Reported content height, capped to the room the card has.
- (CGFloat)cappedContainerHeight {
    return MIN(self.reportedContentHeight, [self maxContentHeight]);
}

- (void)sendMaxHeightIfChanged {
    if (!self.webContentLoaded) {
        return;
    }

    CGFloat maxHeight = [self maxContentHeight];
    if (maxHeight <= 0 || fabs(maxHeight - self.lastSentMaxHeight) < 1.0) {
        return;
    }
    self.lastSentMaxHeight = maxHeight;

    [self sendMessageWithData:@{
        @"name": @"modal-max-height",
        @"data": @{@"maxHeight": @(floor(maxHeight))}
    }];
}

@end

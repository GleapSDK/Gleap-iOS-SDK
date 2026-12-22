//
//  GleapFrameManagerViewController.m
//  Gleap
//
//  Created by Lukas on 13.01.19.
//  Copyright © 2019 Gleap. All rights reserved.
//

#import "GleapFrameManagerViewController.h"
#import "GleapInternal.h"
#import "GleapWebViewSupport.h"
#import "GleapWidgetLoadingView.h"
#import "GleapCore.h"
#import "GleapReplayHelper.h"
#import "GleapSessionHelper.h"
#import "GleapTranslationHelper.h"
#import "GleapConfigHelper.h"
#import "GleapFeedback.h"
#import "GleapFeedback+Widget.h"
#import "GleapWidgetManager.h"
#import "GleapScreenshotManager.h"
#import "GleapUIHelper.h"
#import "GleapPreFillHelper.h"
#import "GleapAgentToolHelper.h"
#import "GleapCaptureManager.h"
#import "GleapGrant.h"
#import "GleapProtectedFiles.h"
#import <objc/runtime.h>

// How long we may take to answer the widget's `collect-ticket-data` request. The widget waits 3 s
// for an app and then drops the whole payload; reading the unified log takes 0.7 s and more, so a
// shorter limit leaves os_log and Logger lines out of every ticket.
static NSTimeInterval const kGleapCollectTicketDataDeadline = 2.0;

// A survey's loading view stays until its page shows something, at the latest this long after the
// page connected (the messenger shows its own loading view 1 s after it got the survey).
static NSTimeInterval const kGleapSurveyLoadingViewCap = 1.5;

static char kGleapPanelCompletionKey;

/// Calls the completion handler of a JavaScript panel exactly once: when it is answered, when it cannot be shown,
/// or at the latest when the panel goes away unanswered (WebKit throws when a handler is never called).
GLEAP_INTERNAL
@interface GleapPanelCompletion : NSObject
- (instancetype)initWithHandler:(void (^)(void))handler;
- (void)call;
@end

@implementation GleapPanelCompletion {
    void (^_handler)(void);
}

- (instancetype)initWithHandler:(void (^)(void))handler {
    self = [super init];
    if (self) {
        _handler = [handler copy];
    }
    return self;
}

- (void)call {
    void (^handler)(void) = _handler;
    _handler = nil;
    if (handler != nil) {
        handler();
    }
}

- (void)dealloc {
    [self call];
}

@end

@interface GleapFrameManagerViewController ()

@property (retain, nonatomic) WKWebView *webView;
@property (retain, nonatomic) UIView *loadingView;
@property (retain, nonatomic) UIActivityIndicatorView *loadingActivityView;
// The page's web content process ended while the widget was off screen: it loads again once the widget is back.
@property (assign, nonatomic) BOOL needsReload;
// Loaded again after its web content process ended: the next ping brings the capture state back.
@property (assign, nonatomic) BOOL reloadedAfterTermination;
// Card surveys: dims what shows through the translucent keyboard (see setUpKeyboardScrim).
@property (retain, nonatomic) UIView *keyboardScrimView;
// Surveys: the page has something to show (a card its height, a full screen survey itself).
@property (assign, nonatomic) BOOL surveyContentShown;
// Downloads and shows the conversation's protected files (open-protected-file).
@property (retain, nonatomic) GleapProtectedFiles *protectedFiles;

@end

@implementation GleapFrameManagerViewController

- (id)initWithFormat:(NSString *)format
{
   self = [super initWithNibName: nil bundle:nil];
   if (self != nil)
   {
       self.connected = NO;
       self.isCardSurvey = [format isEqualToString: @"survey"];
       self.isSurvey = [format hasPrefix: @"survey"];
       
       // Apply preview only if not simple survey.
       if (!self.isCardSurvey) {
           self.view.backgroundColor = [UIColor colorWithRed: 0.0 green: 0.0 blue: 0.0 alpha: 0.7];
           [self updateThemeColors];
       }
   }
   return self;
}

// Applies the config background and the loading view's colors and background
// image (they change with the color scheme).
- (void)updateThemeColors {
    if (self.isCardSurvey) {
        return;
    }
    
    NSDictionary *config = GleapConfigHelper.sharedInstance.config;
    if (config != nil) {
        NSString *backgroundColor = [config objectForKey: @"backgroundColor"];
        if (backgroundColor != nil && backgroundColor.length > 0) {
            self.view.backgroundColor = [GleapUIHelper colorFromHexString: backgroundColor];
        } else {
            self.view.backgroundColor = [UIColor systemBackgroundColor];
        }
    }
    
    if ([self.loadingView isKindOfClass: [GleapWidgetLoadingView class]]) {
        [(GleapWidgetLoadingView *)self.loadingView updateThemeFromConfig: config];
    }
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.view.userInteractionEnabled = NO;
    [self createWebView];
    [self setupLoadingView];
    if (self.isCardSurvey) {
        [self setUpKeyboardScrim];
    }
}

// A card survey's view is clear: the page dims the app itself (rgba(0,0,0,0.25) on its body).
// While the keyboard is up, WebKit scrolls the focused field into view and the strip it uncovers
// at the bottom is not page, so the translucent keyboard showed the app undimmed. A scrim behind
// the web view covers exactly the keyboard's part of the screen; elsewhere the page's own dim
// stays the only one, so nothing is dimmed twice.
- (void)setUpKeyboardScrim {
    UIView *scrim = [[UIView alloc] initWithFrame: CGRectMake(0, CGRectGetMaxY(self.view.bounds), CGRectGetWidth(self.view.bounds), 0)];
    scrim.backgroundColor = [UIColor colorWithRed: 10.0 / 255.0 green: 12.0 / 255.0 blue: 16.0 / 255.0 alpha: 0.25];
    scrim.userInteractionEnabled = NO;
    [self.view insertSubview: scrim atIndex: 0];
    self.keyboardScrimView = scrim;

    [[NSNotificationCenter defaultCenter] addObserver: self selector: @selector(keyboardWillChangeFrame:) name: UIKeyboardWillChangeFrameNotification object: nil];
    [[NSNotificationCenter defaultCenter] addObserver: self selector: @selector(keyboardWillChangeFrame:) name: UIKeyboardWillHideNotification object: nil];
}

- (void)keyboardWillChangeFrame:(NSNotification *)notification {
    UIView *scrim = self.keyboardScrimView;
    if (scrim == nil || self.view.window == nil) {
        return;
    }
    CGRect bounds = self.view.bounds;
    CGFloat top = CGRectGetMaxY(bounds);
    if (![notification.name isEqualToString: UIKeyboardWillHideNotification]) {
        CGRect keyboard = [[notification.userInfo objectForKey: UIKeyboardFrameEndUserInfoKey] CGRectValue];
        CGRect overlap = CGRectIntersection(bounds, [self.view convertRect: keyboard fromCoordinateSpace: self.view.window.screen.coordinateSpace]);
        if (!CGRectIsNull(overlap) && overlap.size.height > 0) {
            top = CGRectGetMinY(overlap);
        }
    }
    CGRect frame = CGRectMake(0, top, CGRectGetWidth(bounds), CGRectGetMaxY(bounds) - top);
    NSTimeInterval duration = [[notification.userInfo objectForKey: UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationCurve curve = [[notification.userInfo objectForKey: UIKeyboardAnimationCurveUserInfoKey] integerValue];
    [UIView animateWithDuration: duration delay: 0 options: (UIViewAnimationOptions)(curve << 16) | UIViewAnimationOptionBeginFromCurrentState animations:^{
        scrim.frame = frame;
    } completion: nil];
}

- (void)setupLoadingView {
    if (self.isCardSurvey) {
        UIView *loadingView = [UIView new];
        self.loadingView = loadingView;

        // Card surveys keep the centered spinner over a dimmed backdrop.
        UIActivityIndicatorView *loadingActivityView = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [loadingActivityView startAnimating];
        loadingView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.5];
        loadingActivityView.color = UIColor.whiteColor;

        [self.view addSubview: loadingView];
        loadingView.translatesAutoresizingMaskIntoConstraints = NO;
        [self pinEdgesFrom: loadingView to: self.view];

        loadingActivityView.translatesAutoresizingMaskIntoConstraints = NO;
        [loadingView addSubview: loadingActivityView];
        [[loadingActivityView.centerXAnchor constraintEqualToAnchor: loadingView.centerXAnchor] setActive:YES];
        [[loadingActivityView.centerYAnchor constraintEqualToAnchor: loadingView.centerYAnchor] setActive:YES];
        self.loadingActivityView = loadingActivityView;
        return;
    }

    // Add the loading view to the hierarchy FIRST so it has resolved bounds
    // before we build the background onto it.
    GleapWidgetLoadingView *loadingView = [GleapWidgetLoadingView new];
    self.loadingView = loadingView;
    [self.view addSubview: loadingView];
    loadingView.translatesAutoresizingMaskIntoConstraints = NO;
    [self pinEdgesFrom: loadingView to: self.view];

    // Widget loader: mirror the messenger's home background so the reveal is
    // seamless. No spinner — the background itself is the loading indicator
    // (matches the web SDK). Actual home entrance animations run inside the
    // webview once it boots.
    [loadingView setUpFromConfig: GleapConfigHelper.sharedInstance.config];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [GleapWebViewSupport removeMessageHandlerNamed: @"gleapCallback" fromWebView: _webView];
}

- (void)invalidateTimeout {
    if (self.timeoutTimer) {
        [self.timeoutTimer invalidate];
        self.timeoutTimer = nil;
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear: animated];
    [self invalidateTimeout];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear: animated];
    if (self.needsReload) {
        self.needsReload = NO;
        [self reloadWidgetPage];
    }
}

- (void)closeWidget: (void (^)(void))completion {
    self.connected = NO;
    // A survey that never came on screen gets no viewWillDisappear: its timeout would close the next widget.
    [self invalidateTimeout];
    
    [[GleapWidgetManager sharedInstance] closeWidgetWithAnimation: !self.isCardSurvey andCompletion:^{
        if (completion != nil) {
            completion();
        }
    }];
}

- (void)sendSessionUpdate {
    NSDictionary *currentSession = @{};
    if (GleapSessionHelper.sharedInstance.currentSession != nil) {
        currentSession = [GleapSessionHelper.sharedInstance.currentSession widgetDictionary];
    }
    
    NSMutableDictionary *sessionUpdateData = [[NSMutableDictionary alloc] initWithDictionary: @{
        @"sessionData": currentSession,
        @"apiUrl": GleapObjectOrNull(Gleap.sharedInstance.apiUrl),
        @"sdkKey": Gleap.sharedInstance.projectId,
        // Lets the widget hand a verified contact's session over (adopt-session) and have the app
        // open a protected conversation file (open-protected-file).
        @"capabilities": @{ @"adoptSession": @(YES), @"openProtectedFile": @(YES) }
    }];
    
    // The grant of a signed identify: the Messenger sends it as Gleap-Grant on its own requests.
    NSString *grant = [[GleapGrant sharedInstance] grantForGleapId: GleapSessionHelper.sharedInstance.currentSession.gleapId];
    [sessionUpdateData setObject: GleapObjectOrNull(grant) forKey: @"grant"];
    
    // Pass the realtime host (region) to the widget.
    NSString *realtimeHost = Gleap.sharedInstance.realtimeHost;
    if (realtimeHost != nil && realtimeHost.length > 0) {
        [sessionUpdateData setObject: realtimeHost forKey: @"realtimeHost"];
    }
    
    [self sendMessageWithData: @{
        @"name": @"session-update",
        @"data": sessionUpdateData
    }];
    
    // A file waiting for a renewed file session.
    [self.protectedFiles sessionDidChange];
}

- (void)sendConfigUpdate {
    if (GleapConfigHelper.sharedInstance.config == nil || GleapConfigHelper.sharedInstance.projectActions == nil) {
        return;
    }
    
    [self sendMessageWithData: @{
        @"name": @"config-update",
        @"data": @{
            @"config": GleapConfigHelper.sharedInstance.config,
            @"actions": GleapConfigHelper.sharedInstance.projectActions,
            @"overrideLanguage": GleapObjectOrNull(GleapTranslationHelper.sharedInstance.language),
            @"isApp": @(YES),
            // Surveys 2.0: this SDK fires the survey callbacks from notify-event outbound-sent
            // (surveyCompleted:), so the messenger sends no legacy send-feedback after a completion.
            @"surveyCallbacks": @(YES),
        }
    }];
}

// Full-screen presentations (iPad) extend the web view under the status bar
// and home indicator. env(safe-area-inset-*) is only available to the shell
// page, not to the messenger's iframe, and WebKit populates it late — so the
// insets the view controller knows for certain are sent explicitly. The
// messenger pads its headers with the top inset (--safe-area-top). Sent on
// connect and whenever UIKit reports a change (rotation, multitasking).
- (void)sendSafeAreaInsets {
    UIEdgeInsets insets = self.view.safeAreaInsets;
    [self sendMessageWithData: @{
        @"name": @"safe-area-update",
        @"data": @{
            @"top": @(MAX(0, insets.top)),
            @"right": @(MAX(0, insets.right)),
            @"bottom": @(MAX(0, insets.bottom)),
            @"left": @(MAX(0, insets.left)),
        }
    }];
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    if (self.connected) {
        [self sendSafeAreaInsets];
    }
}

- (void)sendPreFillData {
    NSDictionary *preFillData;
    GleapPreFillHelper *helper = [GleapPreFillHelper sharedInstance];
    @synchronized (helper) {
        preFillData = [helper.preFillData copy];
    }
    [self sendMessageWithData: @{
        @"name": @"prefill-form-data",
        @"data": preFillData ?: @{}
    }];
}

- (void)sendMessageWithData:(NSDictionary *)data {
    // Only the Messenger page gets messages (the session, the grant), as on Android.
    [GleapWebViewSupport sendMessage: data toFunction: @"sendMessage" inWebView: self.webView onlyOnPage: Gleap.sharedInstance.frameUrl];
}

- (void)stopLoading {
    self.view.userInteractionEnabled = YES;

    // A survey not on screen yet (held back until it has something to show) appears without the loading view.
    if (self.isSurvey && self.view.window == nil) {
        self.loadingView.hidden = YES;
        self.webView.alpha = 1.0;
        return;
    }

    // Cross-fade: the loading background (showing the same colors/image) fades
    // out as the webview fades in, so the hand-off reads as continuous. The
    // messenger's own home entrance animations then play inside the webview.
    if (self.loadingView != nil && !self.loadingView.hidden) {
        UIView *loadingView = self.loadingView;
        [UIView animateWithDuration: 0.3 delay: 0.0 options: UIViewAnimationOptionCurveEaseInOut animations:^{
            self.webView.alpha = 1.0;
            loadingView.alpha = 0.0;
        } completion:^(BOOL finished) {
            [loadingView setHidden: YES];
        }];
    } else {
        self.webView.alpha = 1.0;
    }
}

- (void)sendWidgetStatusUpdate {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try
        {
            [self sendMessageWithData: @{
                @"name": @"widget-status-update",
                @"data": @{
                    @"isWidgetOpen": @(YES)
                }
            }];
        }
        @catch(id exception) {}
    });
}

#pragma mark - Messages from the widget

- (void)userContentController:(WKUserContentController*)userContentController didReceiveScriptMessage:(WKScriptMessage*)message {
    if (![message.name isEqualToString: @"gleapCallback"] || ![GleapWebViewSupport isTrustedMessage: message forPageURL: Gleap.sharedInstance.frameUrl] || ![message.body isKindOfClass: [NSDictionary class]]) { return; }
    NSDictionary *body = (NSDictionary *)message.body;
    NSString *name = [body[@"name"] isKindOfClass: [NSString class]] ? body[@"name"] : nil;
    id messageData = body[@"data"];
    
    if ([name isEqualToString: @"ping"]) {
        [self widgetDidConnect];
    } else if ([name isEqualToString: @"tool-execution"]) {
        [self notifyToolExecution: messageData];
    } else if ([name isEqualToString: @"frontend-tool-execute"]) {
        [self executeFrontendTool: messageData];
    } else if ([name isEqualToString: @"collect-ticket-data"]) {
        [self replyWithTicketData];
    } else if ([name isEqualToString: @"cleanup-drawings"]) {
        [GleapScreenshotManager sharedInstance].updatedScreenshot = nil;
    } else if ([name isEqualToString: @"close-widget"]) {
        [self closeWidget: nil];
    } else if ([name isEqualToString: @"adopt-session"]) {
        if ([messageData isKindOfClass: [NSDictionary class]]) {
            [[GleapSessionHelper sharedInstance] adoptSessionWithId: [messageData objectForKey: @"gleapId"] hash: [messageData objectForKey: @"gleapHash"]];
        }
    } else if ([name isEqualToString: @"screenshot-updated"]) {
        [self updateScreenshotFromDataURL: messageData];
    } else if ([name isEqualToString: @"run-custom-action"]) {
        [self runCustomAction: messageData shareToken: [message.body objectForKey: @"shareToken"]];
    } else if ([name isEqualToString: @"open-url"]) {
        [self openURLFromWidget: messageData];
    } else if ([name isEqualToString: @"open-protected-file"]) {
        if ([messageData isKindOfClass: [NSDictionary class]]) {
            [self.protectedFiles openFileAtURL: [messageData objectForKey: @"url"] name: [messageData objectForKey: @"name"]];
        }
    } else if ([name isEqualToString: @"notify-event"]) {
        [self handleWidgetEvent: messageData];
    } else if ([name isEqualToString: @"send-feedback"]) {
        [self sendFeedbackFromWidget: messageData];
    } else if ([name hasPrefix: @"capture-"]) {
        // capture-start, capture-cancel, capture-done, capture-editor.
        [[GleapCaptureManager sharedInstance] handleWidgetMessage: name data: messageData];
    } else if ([name hasPrefix: @"survey-"] || [name isEqualToString: @"sheet-viewport"] || [name isEqualToString: @"height-update"]) {
        // Surveys 2.0 lifecycle (survey-shown, -answered, -completed, -closed, -legacy) and the
        // shell's layout messages: the shell page handles them; completion reaches the app
        // through notify-event outbound-sent.
        // The first sign of something to show: a card's height, a full screen survey (or the
        // legacy form) shown.
        if (self.isSurvey && ([name isEqualToString: @"height-update"] ||
                              (!self.isCardSurvey && ([name isEqualToString: @"survey-shown"] || [name isEqualToString: @"survey-legacy"])))) {
            [self showSurveyContent];
        }
    }
}

// A survey with nothing to ask (every question skipped as known) closes before this: it was never
// on screen, nor was its loading view.
- (void)showSurveyContent {
    if (self.surveyContentShown) {
        return;
    }
    self.surveyContentShown = YES;
    [self stopLoading];
    if (self.delegate != nil && [self.delegate respondsToSelector: @selector(surveyContentShown)]) {
        [self.delegate surveyContentShown];
    }
}

- (void)widgetDidConnect {
    [self invalidateTimeout];
    self.connected = YES;
    BOOL reloaded = self.reloadedAfterTermination;
    self.reloadedAfterTermination = NO;
    // A survey's loading view goes once its page shows something (showSurveyContent).
    NSTimeInterval loadingViewDelay = self.isSurvey ? kGleapSurveyLoadingViewCap : 0.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, loadingViewDelay * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [self stopLoading];
    });
    
    [self sendWidgetStatusUpdate];
    [self sendConfigUpdate];
    [self sendSafeAreaInsets];
    [self sendSessionUpdate];
    [self sendPreFillData];
    [self sendScreenshotUpdate];
    [self sendCaptureCapabilities];
    if (reloaded) {
        [[GleapCaptureManager sharedInstance] widgetPageDidReload];
    }
    
    if (self.delegate != nil && [self.delegate respondsToSelector:@selector(connected)]) {
        [self.delegate connected];
    }
}

// What the app can capture for the widget's capture requests; widgets that never hear this offer uploads only.
- (void)sendCaptureCapabilities {
    @try {
        [self sendMessageWithData: @{
            @"name": @"capture-capabilities",
            @"data": [[GleapCaptureManager sharedInstance] widgetCapabilities]
        }];
    }
    @catch(id exception) {}
}

- (void)notifyToolExecution:(NSDictionary *)toolExecution {
    if ([toolExecution isKindOfClass: [NSDictionary class]] && Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(onToolExecution:)]) {
        [Gleap.sharedInstance.delegate onToolExecution: toolExecution];
    }
}

- (void)executeFrontendTool:(NSDictionary *)toolCall {
    if (![toolCall isKindOfClass: [NSDictionary class]]) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[GleapAgentToolHelper sharedInstance] executeToolWithData: toolCall completion:^(NSDictionary *resultData) {
        [weakSelf sendMessageWithData: @{
            @"name": @"frontend-tool-result",
            @"data": resultData
        }];
    }];
}

- (void)replyWithTicketData {
    // The widget waits a fixed time for this reply and silently
    // creates the ticket with NO data at all when it is late — not just
    // without console logs, but without environment data, custom data and
    // tags too. So nothing here may block on slow collection: everything
    // except the console log is read from memory and is instant, and the
    // unified log (OSLogStore, slow on a busy app) is read under a
    // deadline and left out when it misses it.
    GleapFeedback *feedback = [[GleapFeedback alloc] init];
    __weak typeof(self) weakSelf = self;
    [feedback prepareDataWithDeadline: kGleapCollectTicketDataDeadline completion:^{
        [weakSelf sendMessageWithData: @{
            @"name": @"collect-ticket-data",
            @"data": [feedback widgetTicketData]
        }];
    }];
}

- (void)updateScreenshotFromDataURL:(NSString *)dataURL {
    if (dataURL == nil) {
        return;
    }
    @try
    {
        NSString *screenshotBase64String = [dataURL stringByReplacingOccurrencesOfString: @"data:image/png;base64," withString: @""];
        NSData *dataEncoded = [[NSData alloc] initWithBase64EncodedString: screenshotBase64String options:0];
        if (dataEncoded != nil) {
            [GleapScreenshotManager sharedInstance].updatedScreenshot = [UIImage imageWithData:dataEncoded];
        }
    }
    @catch(id exception) {}
}

- (void)runCustomAction:(NSString *)action shareToken:(NSString *)shareToken {
    if (![action isKindOfClass: [NSString class]]) {
        return;
    }
    shareToken = [shareToken isKindOfClass: [NSString class]] ? shareToken : nil;
    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(customActionCalled:withShareToken:)]) {
        [Gleap.sharedInstance.delegate customActionCalled: action withShareToken: shareToken];
    }
    
    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(customActionCalled:)]) {
        [Gleap.sharedInstance.delegate customActionCalled: action];
    }
}

- (void)openURLFromWidget:(NSString *)url {
    if (![url isKindOfClass: [NSString class]]) {
        return;
    }
    // A blob: URL only exists inside the page: nothing outside can open it, and handing it on
    // as an app link closed the widget.
    if ([[[url stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString] hasPrefix: @"blob:"]) {
        return;
    }
    // A protected conversation file needs the file session: a browser only gets a 403.
    if ([self.protectedFiles openFileAtURL: url name: nil]) {
        return;
    }
    if (Gleap.sharedInstance.closeWidgetOnExternalLinkOpen == YES) {
        [self closeWidget:^{
            [Gleap handleURL: url];
        }];
    } else {
        [Gleap handleURL: url];
    }
}

- (void)handleWidgetEvent:(NSDictionary *)event {
    if (![event isKindOfClass: [NSDictionary class]]) {
        return;
    }
    NSString *eventType = [[event objectForKey: @"type"] isKindOfClass: [NSString class]] ? [event objectForKey: @"type"] : nil;
    NSDictionary *eventData = [[event objectForKey: @"data"] isKindOfClass: [NSDictionary class]] ? [event objectForKey: @"data"] : nil;
    
    if ([eventType isEqualToString: @"flow-started"]) {
        [GleapScreenshotManager sharedInstance].updatedScreenshot = nil;

        if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(feedbackFlowStarted:)]) {
            [Gleap.sharedInstance.delegate feedbackFlowStarted: eventData];
        }
    } else if ([eventType isEqualToString: @"outbound-sent"]) {
        [self surveyCompleted: eventData];
    }
}

// A Surveys 2.0 survey was completed. Its answers are saved by the messenger itself (no
// send-feedback), so the callbacks and the outbound-<id>-submitted event a legacy survey gets
// after sending come from here, in the legacy shape: feedbackSent: {formData, type} with the
// answers by key, outboundSent: {outboundId, outbound, formData} plus what the messenger adds (surveyId,
// responseId, endingId, status). Once per response, also when the page reports it again.
- (void)surveyCompleted:(NSDictionary *)eventData {
    @try {
        if (![eventData isKindOfClass: [NSDictionary class]]) {
            return;
        }
        id outboundId = [eventData objectForKey: @"outboundId"];
        id formData = [eventData objectForKey: @"formData"];
        if (![formData isKindOfClass: [NSDictionary class]]) {
            formData = @{};
        }

        id responseId = [eventData objectForKey: @"responseId"];
        if ([responseId isKindOfClass: [NSString class]] && [responseId length] > 0) {
            static NSMutableSet *reportedResponses;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^{
                reportedResponses = [[NSMutableSet alloc] init];
            });
            @synchronized (reportedResponses) {
                if ([reportedResponses containsObject: responseId]) {
                    return;
                }
                [reportedResponses addObject: responseId];
            }
        }

        if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(feedbackSent:)]) {
            // The shape GleapFeedback reports a sent legacy survey in.
            [Gleap.sharedInstance.delegate feedbackSent: @{ @"formData": formData, @"type": @"SURVEY" }];
        }

        if (![outboundId isKindOfClass: [NSString class]] || [outboundId length] == 0) {
            return;
        }

        [Gleap trackEvent: [NSString stringWithFormat: @"outbound-%@-submitted", outboundId] withData: formData];

        if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(outboundSent:)]) {
            NSMutableDictionary *sent = [[NSMutableDictionary alloc] initWithDictionary: eventData];
            [sent setObject: outboundId forKey: @"outboundId"];
            [sent setObject: GleapObjectOrNull([eventData objectForKey: @"outbound"]) forKey: @"outbound"];
            [sent setObject: formData forKey: @"formData"];
            [Gleap.sharedInstance.delegate outboundSent: sent];
        }
    } @catch (id exception) {}
}

- (void)sendFeedbackFromWidget:(NSDictionary *)messageData {
    if (![messageData isKindOfClass: [NSDictionary class]]) {
        return;
    }
    NSDictionary *formData = [messageData objectForKey: @"formData"];
    NSDictionary *action = [messageData objectForKey: @"action"];
    NSString *outboundId = [messageData objectForKey: @"outboundId"];
    
    GleapFeedback *feedback = [GleapFeedback feedbackFromWidgetMessage: messageData];
    [feedback send:^(bool success, NSDictionary* data) {
        if (success) {
            [self sendMessageWithData: @{
                @"name": @"feedback-sent",
                @"data": data
            }];
            
            @try {
                if (outboundId != nil) {
                    [Gleap trackEvent: [NSString stringWithFormat: @"outbound-%@-submitted", outboundId] withData: formData];
                    
                    // Notify about outbound sent event.
                    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(outboundSent:)]) {
                        [Gleap.sharedInstance.delegate outboundSent: @{
                            @"outboundId": GleapObjectOrNull(outboundId),
                            @"outbound": GleapObjectOrNull(action),
                            @"formData": GleapObjectOrNull(formData),
                        }];
                    }
                }
            } @catch (id exp) {}
        } else {
            NSError *error;
            NSData *jsonData = [NSJSONSerialization dataWithJSONObject:data options:0 error:&error];
            
            NSString *jsonString;
            if (!jsonData) {
                NSLog(@"Error converting data to JSON: %@", error);
                jsonString = @"{\"error\": \"Conversion to JSON failed\"}";
            } else {
                jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
            }

            [self sendMessageWithData: @{
                @"name": @"feedback-sending-failed",
                @"data": jsonString
            }];
        }
    }];
}

- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))completionHandler
{
    // Shown when possible; otherwise (off screen, or while the widget is on its way in or out, when UIKit refuses to
    // present) the page goes on at once.
    GleapPanelCompletion *completion = [[GleapPanelCompletion alloc] initWithHandler: completionHandler];
    @try {
        if (![self canPresentPanel]) {
            [completion call];
            return;
        }
        UIAlertController *alertController = [UIAlertController alertControllerWithTitle:message
                                                                                 message:nil
                                                                          preferredStyle:UIAlertControllerStyleAlert];
        [alertController addAction:[UIAlertAction actionWithTitle:@"OK"
                                                            style:UIAlertActionStyleCancel
                                                          handler:^(UIAlertAction *action) {
                                                              [completion call];
                                                          }]];
        // Dismissed without a tap (the widget minimized or closed under it): the handler runs when the alert goes.
        objc_setAssociatedObject(alertController, &kGleapPanelCompletionKey, completion, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self presentViewController:alertController animated:YES completion:^{}];
        // A refused presentation reports nothing.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (alertController.presentingViewController == nil && !alertController.isBeingPresented) {
                [completion call];
            }
        });
    } @catch (NSException *exception) {
        [completion call];
    }
}

// The widget is on screen and settled, with nothing presented over it.
- (BOOL)canPresentPanel {
    UIViewController *container = self.navigationController ?: self;
    return self.view.window != nil
        && ![GleapWidgetManager sharedInstance].widgetMinimized
        && container.presentingViewController != nil
        && !container.isBeingPresented
        && !container.isBeingDismissed
        && self.presentedViewController == nil;
}

- (WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures {
    if (![self.protectedFiles openFileAtURL: navigationAction.request.URL.absoluteString name: nil]) {
        [GleapWebViewSupport presentURLInSafari: navigationAction.request.URL from: self];
    }
    return nil;
}

- (GleapProtectedFiles *)protectedFiles {
    if (_protectedFiles == nil) {
        _protectedFiles = [[GleapProtectedFiles alloc] initWithPresenter: self];
    }
    return _protectedFiles;
}

- (void)createWebView {
    // Videos in the conversation (screen recordings, video attachments) play inline, as in the banner and modal;
    // playback still needs a tap (WebKit's default: media requires a user action).
    WKWebViewConfiguration *webConfig = [GleapWebViewSupport configurationWithMessageHandler: self name: @"gleapCallback" allowsInlineMediaPlayback: YES];
    self.webView = [[WKWebView alloc] initWithFrame:self.view.frame configuration: webConfig];
    [GleapWebViewSupport makeWebViewTransparent: self.webView];
    [GleapWebViewSupport disableScrollingInWebView: self.webView];
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.allowsBackForwardNavigationGestures = NO;
    
    [self.view addSubview: self.webView];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    [self pinEdgesFrom: self.webView to: self.view];
    
    self.timeoutTimer = [NSTimer scheduledTimerWithTimeInterval: 15
                                         target: self
                                       selector: @selector(requestTimedOut:)
                                       userInfo: nil
                                        repeats: NO];
    NSURLRequest * request = [NSURLRequest requestWithURL: [NSURL URLWithString: Gleap.sharedInstance.frameUrl]];
    [self.webView loadRequest: request];
}

- (void)sendScreenshotUpdate {
    UIImage *screenshot = [GleapScreenshotManager getScreenshot];
    if (screenshot == nil) { return; }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @try {
            NSData *data = UIImagePNGRepresentation(screenshot);
            NSString *base64Data = [data base64EncodedStringWithOptions: 0];
            if (base64Data.length == 0) { return; }
            NSString *image = [@"data:image/png;base64," stringByAppendingString: base64Data];
            // The controller and its web view must not be released on this thread.
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf sendMessageWithData: @{ @"name": @"screenshot-update", @"data": image }];
            });
        } @catch(id exception) {}
    });
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self loadingFailed: error];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self loadingFailed: error];
}

// iOS ends a web content process under memory pressure (likely while the widget is minimized for a capture): the
// page is gone and the widget would stay blank.
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    @try {
        NSLog(@"[GLEAP_SDK] The widget page stopped (its web content process ended); it loads again.");
        self.connected = NO;
        if (self.view.window == nil) {
            self.needsReload = YES;
            return;
        }
        [self reloadWidgetPage];
    } @catch (NSException *exception) {}
}

- (void)reloadWidgetPage {
    self.reloadedAfterTermination = YES;
    self.connected = NO;
    self.view.userInteractionEnabled = NO;
    if (self.loadingView != nil) {
        self.loadingView.hidden = NO;
        self.loadingView.alpha = 1.0;
        [self.view bringSubviewToFront: self.loadingView];
    }
    [self invalidateTimeout];
    self.timeoutTimer = [NSTimer scheduledTimerWithTimeInterval: 15
                                         target: self
                                       selector: @selector(requestTimedOut:)
                                       userInfo: nil
                                        repeats: NO];
    NSURL *url = [NSURL URLWithString: Gleap.sharedInstance.frameUrl];
    if (url != nil) {
        [self.webView loadRequest: [NSURLRequest requestWithURL: url]];
    }
}

- (void)requestTimedOut:(id)sender {
    if (self.delegate != nil && [self.delegate respondsToSelector:@selector(failedToConnect)]) {
        [self.delegate failedToConnect];
    }
    [self closeWidget: nil];
}

- (void)loadingFailed:(NSError *)error {
    if (self.isSurvey && self.view.window == nil) {
        // A survey held back until it has something to show: there is nothing to show the error on.
        [self closeWidget: nil];
        return;
    }
    self.view.userInteractionEnabled = YES;
    UIAlertController *alertController = [UIAlertController alertControllerWithTitle: error.localizedDescription
                                                                             message: nil
                                                                      preferredStyle: UIAlertControllerStyleAlert];
    [alertController addAction:[UIAlertAction actionWithTitle:@"OK"
                                                        style:UIAlertActionStyleCancel
                                                      handler:^(UIAlertAction *action) {
        [self closeWidget: nil];
    }]];
    [self presentViewController:alertController animated:YES completion:^{}];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    if (navigationAction.navigationType == WKNavigationTypeLinkActivated) {
        // A protected file opens in the app (it needs the file session), any other link outside.
        if (![self.protectedFiles openFileAtURL: url.absoluteString name: nil]) {
            [GleapWebViewSupport openTappedLink: url from: self];
        }
        return decisionHandler(WKNavigationActionPolicyCancel);
    }
    
    // The Messenger web view never leaves the Messenger (as on Android): any other main frame
    // navigation (a script redirect, a form) opens outside, http(s) in Safari, the rest nowhere.
    if (navigationAction.targetFrame.isMainFrame && ![GleapWebViewSupport isURL: url sameOriginAsPageURL: Gleap.sharedInstance.frameUrl]) {
        if ([self.protectedFiles openFileAtURL: url.absoluteString name: nil]) {
            return decisionHandler(WKNavigationActionPolicyCancel);
        }
        NSString *scheme = [url.scheme lowercaseString];
        if ([scheme isEqualToString: @"https"] || [scheme isEqualToString: @"http"] || [scheme isEqualToString: @"mailto"]) {
            [GleapWebViewSupport openTappedLink: url from: self];
        }
        return decisionHandler(WKNavigationActionPolicyCancel);
    }
    
    return decisionHandler(WKNavigationActionPolicyAllow);
}

- (void)pinEdgesFrom:(UIView *)subView to:(UIView *)parent {
    NSLayoutConstraint *trailing = [NSLayoutConstraint
                                    constraintWithItem: subView
                                    attribute: NSLayoutAttributeTrailing
                                    relatedBy: NSLayoutRelationEqual
                                    toItem: parent
                                    attribute: NSLayoutAttributeTrailing
                                    multiplier: 1.0f
                                    constant: 0.f];
    NSLayoutConstraint *leading = [NSLayoutConstraint
                                       constraintWithItem: subView
                                       attribute: NSLayoutAttributeLeading
                                       relatedBy: NSLayoutRelationEqual
                                       toItem: parent
                                       attribute: NSLayoutAttributeLeading
                                       multiplier: 1.0f
                                       constant: 0.f];
    [parent addConstraint: leading];
    [parent addConstraint: trailing];
    
    NSLayoutConstraint *bottom =[NSLayoutConstraint
                                 constraintWithItem: subView
                                 attribute: NSLayoutAttributeBottom
                                 relatedBy: NSLayoutRelationEqual
                                 toItem: parent
                                 attribute: NSLayoutAttributeBottom
                                 multiplier: 1.0f
                                 constant: 0.f];
    NSLayoutConstraint *top =[NSLayoutConstraint
                              constraintWithItem: subView
                              attribute: NSLayoutAttributeTop
                              relatedBy: NSLayoutRelationEqual
                              toItem: parent
                              attribute: NSLayoutAttributeTop
                              multiplier: 1.0f
                              constant: 0.f];
    [parent addConstraint: top];
    [parent addConstraint: bottom];
}

@end

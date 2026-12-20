//
//  GleapWebViewSupport.m
//  Gleap
//

#import "GleapWebViewSupport.h"
#import <SafariServices/SafariServices.h>

// WKUserContentController keeps its message handlers strongly, and the owner of a web view keeps
// the web view and with it the controller. Registering the owner itself made a cycle that kept
// every closed widget, banner and modal (and its web view) alive; this proxy forwards the
// messages without keeping the owner.
GLEAP_INTERNAL
@interface GleapWeakScriptMessageHandler : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak, nullable) id<WKScriptMessageHandler> handler;
@end

@implementation GleapWeakScriptMessageHandler

- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    [self.handler userContentController: userContentController didReceiveScriptMessage: message];
}

@end

@implementation GleapWebViewSupport

+ (WKWebViewConfiguration *)configurationWithMessageHandler:(id<WKScriptMessageHandler>)handler
                                                       name:(NSString *)name
                                  allowsInlineMediaPlayback:(BOOL)allowsInlineMediaPlayback {
    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    WKUserContentController *userController = [[WKUserContentController alloc] init];
    GleapWeakScriptMessageHandler *proxy = [[GleapWeakScriptMessageHandler alloc] init];
    proxy.handler = handler;
    [userController addScriptMessageHandler: proxy name: name];
    configuration.userContentController = userController;
    if (allowsInlineMediaPlayback) {
        configuration.allowsInlineMediaPlayback = YES;
    }
    configuration.websiteDataStore = [self sharedDataStore];
    return configuration;
}

// One non-persistent store for all of the SDK's web views while the app runs: nothing is written
// to disk, but a survey reopened in the same app session finds its localStorage (its answers so
// far) again. A fresh store per web view forgot it on every close. Replaced when the Gleap user
// changes (resetSharedDataStore), so nothing one user left behind reaches the next.
static WKWebsiteDataStore *gleapSharedDataStore = nil;

+ (WKWebsiteDataStore *)sharedDataStore {
    @synchronized (self) {
        if (gleapSharedDataStore == nil) {
            gleapSharedDataStore = [WKWebsiteDataStore nonPersistentDataStore];
        }
        return gleapSharedDataStore;
    }
}

+ (void)resetSharedDataStore {
    @synchronized (self) {
        // The next web view gets a new store; open ones keep theirs until they close.
        gleapSharedDataStore = nil;
    }
}

+ (void)removeMessageHandlerNamed:(NSString *)name fromWebView:(WKWebView *)webView {
    [webView.configuration.userContentController removeScriptMessageHandlerForName: name];
}

+ (BOOL)isTrustedMessage:(WKScriptMessage *)message forPageURL:(NSString *)pageURL {
    WKFrameInfo *frame = message.frameInfo;
    WKSecurityOrigin *origin = frame.securityOrigin;
    if ([self acceptsMessageFromMainFrame: frame.isMainFrame protocol: origin.protocol host: origin.host port: origin.port forPageURL: pageURL]) {
        return YES;
    }
    NSLog(@"[GLEAP_SDK] Ignored the message %@ from %@://%@ (%@).", message.name, origin.protocol, origin.host, frame.isMainFrame ? @"main frame" : @"subframe");
    return NO;
}

+ (BOOL)acceptsMessageFromMainFrame:(BOOL)isMainFrame host:(NSString *)host forPageURL:(NSString *)pageURL {
    return isMainFrame && [self isHost: host ofPageURL: pageURL];
}

+ (BOOL)acceptsMessageFromMainFrame:(BOOL)isMainFrame protocol:(NSString *)protocol host:(NSString *)host port:(NSInteger)port forPageURL:(NSString *)pageURL {
    return isMainFrame && [self isProtocol: protocol host: host port: port sameOriginAsPageURL: pageURL];
}

+ (BOOL)isHost:(NSString *)host ofPageURL:(NSString *)pageURL {
    NSString *pageHost = pageURL != nil ? [NSURL URLWithString: pageURL].host : nil;
    return host.length > 0 && pageHost.length > 0 && [host caseInsensitiveCompare: pageHost] == NSOrderedSame;
}

+ (BOOL)isProtocol:(NSString *)protocol host:(NSString *)host port:(NSInteger)port sameOriginAsPageURL:(NSString *)pageURL {
    NSURL *page = pageURL != nil ? [NSURL URLWithString: pageURL] : nil;
    if (page == nil || protocol.length == 0 || host.length == 0) {
        return NO;
    }
    NSString *scheme = [protocol lowercaseString];
    NSString *pageScheme = [page.scheme lowercaseString];
    NSString *pageHost = page.host;
    if (!([scheme isEqualToString: @"https"] || [scheme isEqualToString: @"http"]) || pageScheme == nil || ![scheme isEqualToString: (NSString * _Nonnull)pageScheme]) {
        return NO;
    }
    if (pageHost == nil || pageHost.length == 0 || [host caseInsensitiveCompare: (NSString * _Nonnull)pageHost] != NSOrderedSame) {
        return NO;
    }
    NSInteger effectivePort = port > 0 ? port : ([scheme isEqualToString: @"https"] ? 443 : 80);
    return effectivePort == [self portOfURL: page];
}

+ (WKPermissionDecision)mediaCaptureDecisionForHost:(NSString *)host pageURL:(NSString *)pageURL {
    return [self isHost: host ofPageURL: pageURL] ? WKPermissionDecisionGrant : WKPermissionDecisionPrompt;
}

+ (WKPermissionDecision)mediaCaptureDecisionForOrigin:(WKSecurityOrigin *)origin pageURL:(NSString *)pageURL {
    if (origin == nil) {
        return WKPermissionDecisionPrompt;
    }
    return [self mediaCaptureDecisionForProtocol: origin.protocol host: origin.host port: origin.port pageURL: pageURL];
}

+ (WKPermissionDecision)mediaCaptureDecisionForProtocol:(NSString *)protocol host:(NSString *)host port:(NSInteger)port pageURL:(NSString *)pageURL {
    return [self isProtocol: protocol host: host port: port sameOriginAsPageURL: pageURL] ? WKPermissionDecisionGrant : WKPermissionDecisionPrompt;
}

+ (void)disableScrollingInWebView:(WKWebView *)webView {
    webView.scrollView.scrollEnabled = NO;
    webView.scrollView.bounces = NO;
    webView.scrollView.alwaysBounceVertical = NO;
    webView.scrollView.alwaysBounceHorizontal = NO;
    webView.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
}

+ (void)makeWebViewTransparent:(WKWebView *)webView {
    webView.opaque = NO;
    webView.backgroundColor = UIColor.clearColor;
    webView.scrollView.backgroundColor = UIColor.clearColor;
}

+ (void)sendMessage:(NSDictionary *)data toFunction:(NSString *)function inWebView:(WKWebView *)webView {
    [self sendMessage: data toFunction: function inWebView: webView onlyOnPage: nil];
}

+ (NSInteger)portOfURL:(NSURL *)url {
    if (url.port != nil) {
        return url.port.integerValue;
    }
    return [[url.scheme lowercaseString] isEqualToString: @"https"] ? 443 : 80;
}

+ (BOOL)isURL:(NSURL *)url sameOriginAsPageURL:(NSString *)pageURL {
    NSURL *page = pageURL != nil ? [NSURL URLWithString: pageURL] : nil;
    if (url == nil || page == nil) {
        return NO;
    }
    NSString *scheme = [url.scheme lowercaseString];
    if (!([scheme isEqualToString: @"https"] || [scheme isEqualToString: @"http"]) || ![scheme isEqualToString: [page.scheme lowercaseString]]) {
        return NO;
    }
    if (url.host.length == 0 || page.host.length == 0 || [url.host caseInsensitiveCompare: page.host] != NSOrderedSame) {
        return NO;
    }
    return [self portOfURL: url] == [self portOfURL: page];
}

+ (void)sendMessage:(NSDictionary *)data toFunction:(NSString *)function inWebView:(WKWebView *)webView onlyOnPage:(NSString *)pageURL {
    @try {
        NSError *error;
        NSData *jsonData = [NSJSONSerialization dataWithJSONObject: data options: 0 error: &error];
        if (!jsonData) {
            NSLog(@"[GLEAP_SDK] Error sending message: %@", error);
            return;
        }
        NSString *script = [NSString stringWithFormat: @"%@(%@)", function, [[NSString alloc] initWithData: jsonData encoding: NSUTF8StringEncoding]];
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                if (pageURL != nil && ![self isURL: webView.URL sameOriginAsPageURL: pageURL]) {
                    // The page left the Messenger: nothing of the session is handed to it.
                    return;
                }
                [webView evaluateJavaScript: script completionHandler: nil];
            }
            @catch(id exception) {}
        });
    }
    @catch(id exception) {}
}

+ (BOOL)isHTTPURL:(NSURL *)url {
    NSString *scheme = [url.scheme lowercaseString];
    return [scheme isEqualToString: @"http"] || [scheme isEqualToString: @"https"];
}

+ (void)presentURLInSafari:(NSURL *)url from:(UIViewController *)presenter {
    if (url == nil) {
        return;
    }
    if (![self isHTTPURL: url]) {
        [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
        return;
    }
#if TARGET_OS_MACCATALYST
    [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
#else
    @try {
        if (presenter == nil) {
            [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
            return;
        }
        SFSafariViewController *viewController = [[SFSafariViewController alloc] initWithURL: url];
        viewController.modalPresentationStyle = UIModalPresentationFormSheet;
        viewController.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
        [presenter presentViewController: viewController animated: YES completion: nil];
    } @catch (NSException *exception) {
        NSLog(@"[GLEAP_SDK] Could not open URL: %@", exception);
    }
#endif
}

+ (void)openTappedLink:(NSURL *)url from:(UIViewController *)presenter {
    if (url == nil) {
        return;
    }
    if ([self isHTTPURL: url]) {
        [self presentURLInSafari: url from: presenter];
    } else if ([[UIApplication sharedApplication] canOpenURL: url]) {
        [[UIApplication sharedApplication] openURL: url options: @{} completionHandler: nil];
    }
}

@end

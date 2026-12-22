//
//  GleapCore.m
//  Gleap
//
//  Created by Lukas on 13.01.19.
//  Copyright © 2021 Gleap. All rights reserved.
//

#import "GleapCore.h"
#import "GleapBanner.h"
#import "GleapInternal.h"
#import "GleapFrameManagerViewController.h"
#import "GleapReplayHelper.h"
#import "GleapHttpTrafficRecorder.h"
#import "GleapSessionHelper.h"
#import "GleapUserProperty.h"
#import "GleapEventLogHelper.h"
#import "GleapConfigHelper.h"
#import "GleapConfigHelper+Internal.h"
#import "GleapMetaDataHelper.h"
#import "GleapScreenCaptureHelper.h"
#import "GleapConsoleLogHelper.h"
#import "GleapActivationMethodHelper.h"
#import "GleapScreenshotListener.h"
#import "GleapUIHelper.h"
#import "GleapUIOverlayHelper.h"
#import "GleapCustomDataHelper.h"
#import "GleapAttachmentHelper.h"
#import "GleapTranslationHelper.h"
#import "GleapWidgetManager.h"
#import "GleapFeedback.h"
#import "GleapExternalDataHelper.h"
#import "GleapPreFillHelper.h"
#import "GleapTagHelper.h"
#import "GleapThemeHelper.h"
#import "GleapURLHandler.h"
#import "GleapCaptureManager.h"

@implementation Gleap

/*
 Returns a shared instance (singleton).
 */
+ (instancetype)sharedInstance
{
    static Gleap *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[Gleap alloc] init];
    });
    return sharedInstance;
}

- (id)init {
    self = [super init];
    if (self) {
        [self initHelper];
    }
    return self;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-implementations"
// Deprecated alias of projectId.
- (NSString *)token {
    return self.projectId;
}

- (void)setToken:(NSString *)token {
    self.projectId = token;
}
#pragma clang diagnostic pop

/*
 Init helper.
 */
- (void)initHelper {
    self.projectId = @"";
    [self applyRegion: @"eu"];
    // Only an explicit setRegion / setRealtimeHost sends a realtime host to the
    // widget. By default the widget derives it from apiUrl, so a manually set
    // regional or custom apiUrl is never paired with the EU sockets host.
    self.realtimeHost = nil;
    self.frameUrl = @"https://messenger-app.gleap.io/appnew";
    self.bannerUrl = @"https://outboundmedia.gleap.io";
    self.modalUrl = @"https://outboundmedia.gleap.io/modal";
    self.blacklist = [[NSArray alloc] init];
    self.networkLogPropsToIgnore = [[NSArray alloc] init];
    self.initialized = NO;
    self.closeWidgetOnExternalLinkOpen = NO;
    self.notificationViewOffsetY = 0;
    self.notificationViewOffsetX = 0;
    self.applicationType = NATIVE;
    
    [[GleapMetaDataHelper sharedInstance] startSession];
}

/*
 Region table. The single place where the regional hosts are defined.
 The static widget hosts (frame, banner & modal url) are global and not part of it.
 */
+ (NSDictionary *)regionHosts {
    return @{
        @"eu": @{
            @"apiUrl": @"https://api.eu.gleap.ai",
            @"wsApiUrl": @"wss://ws.eu.gleap.ai",
            @"realtimeHost": @"sockets.eu.gleap.ai"
        },
        @"us": @{
            @"apiUrl": @"https://api.us.gleap.ai",
            @"wsApiUrl": @"wss://ws.us.gleap.ai",
            @"realtimeHost": @"sockets.us.gleap.ai"
        }
    };
}

/*
 Applies the hosts of a region. Returns NO for unknown regions.
 */
- (BOOL)applyRegion: (NSString *)region {
    if (region == nil || ![region isKindOfClass: [NSString class]]) {
        return NO;
    }
    
    NSDictionary *hosts = [[Gleap regionHosts] objectForKey: [region lowercaseString]];
    if (hosts == nil) {
        return NO;
    }
    
    self.apiUrl = [hosts objectForKey: @"apiUrl"];
    self.wsApiUrl = [hosts objectForKey: @"wsApiUrl"];
    self.realtimeHost = [hosts objectForKey: @"realtimeHost"];
    
    return YES;
}

+ (void)setRegion: (NSString *)region {
    if (![[Gleap sharedInstance] applyRegion: region]) {
        NSLog(@"[GLEAP_SDK] Unknown region '%@'. Supported regions are 'eu' and 'us'.", region);
    }
}

+ (void)setActivationMethods: (NSArray *)activationMethods {
    [[GleapActivationMethodHelper sharedInstance] setActivationMethods: activationMethods];
}

+ (void)setAutoActivationMethodsDisabled {
    [GleapActivationMethodHelper setAutoActivationMethodsDisabled];
}

+ (void)setNotificationContainerOffsetX: (int)offsetX y: (int)offsetY {
    [Gleap sharedInstance].notificationViewOffsetX = offsetX;
    [Gleap sharedInstance].notificationViewOffsetY = offsetY;
}

+ (void)setLanguage: (NSString *)language {
    [GleapTranslationHelper setLanguage: language];
}

+ (void)disableConsoleLog {
    GleapConsoleLogHelper.sharedInstance.consoleLogDisabled = YES;
}

+ (void)enableDebugConsoleLog {
    GleapConsoleLogHelper.sharedInstance.debugConsoleLogDisabled = NO;
}

+ (void)attachExternalData:(NSDictionary *)data {
    if (data != nil) {
        [[GleapExternalDataHelper sharedInstance] addEntries: data];
    }
}

+ (void)setDisableInAppNotifications:(Boolean)disableInAppNotifications {
    [GleapEventLogHelper sharedInstance].disableInAppNotifications = disableInAppNotifications;
}

+ (void)startNetworkRecording {
    [[GleapHttpTrafficRecorder sharedRecorder] startRecordingByApp];
}

+ (void)startNetworkRecordingForSessionConfiguration:(NSURLSessionConfiguration *)configuration {
    [[GleapHttpTrafficRecorder sharedRecorder] startRecordingByApp];
}

+ (void)stopNetworkRecording {
    [[GleapHttpTrafficRecorder sharedRecorder] stopRecordingByApp];
}

+ (void)logEvent: (NSString *)name {
    [[GleapEventLogHelper sharedInstance] logEvent: name];
}

+ (void)logEvent: (NSString *)name withData: (NSDictionary *)data {
    [[GleapEventLogHelper sharedInstance] logEvent: name withData: data];
}

+ (void)trackEvent: (NSString *)name {
    [[GleapEventLogHelper sharedInstance] logEvent: name];
}

+ (void)trackEvent: (NSString *)name withData: (NSDictionary *)data {
    [[GleapEventLogHelper sharedInstance] logEvent: name withData: data];
}

+ (BOOL)isActivationMethodActive: (GleapActivationMethod)activationMethod {
    return [GleapActivationMethodHelper isActivationMethodActive: activationMethod];
}

+ (NSArray *)getActivationMethods {
    return [GleapActivationMethodHelper getActivationMethods];
}

+ (void)preFillForm: (NSDictionary *)data {
    // Under the helper's lock: the widget serializes the prefill data on another thread.
    GleapPreFillHelper *helper = [GleapPreFillHelper sharedInstance];
    @synchronized (helper) {
        [helper.preFillData addEntriesFromDictionary: data];
    }
}

/*
 Deprecated alias of initializeWithProjectId: (the Project ID was called "SDK key" / token).
 */
+ (void)initializeWithToken: (NSString *)token {
    [Gleap initializeWithProjectId: token];
}

/*
 Autoconfigure with the Project ID
 */
+ (void)initializeWithProjectId: (NSString *)projectId {
    if ([Gleap sharedInstance].initialized) {
        // Again with the same key: a reloaded JavaScript context (React Native reload or OTA update,
        // Capacitor WebView reload). The session and config stay; the new context's delegate is
        // told again that the config loaded and the SDK initialized, as it waits for that.
        if (projectId != nil && [projectId isEqualToString: [Gleap sharedInstance].projectId]) {
            NSLog(@"[GLEAP_SDK] Gleap has already been initialized with this Project ID.");
            [[GleapConfigHelper sharedInstance] repeatInitializeCallbacks];
            return;
        }
        NSLog(@"[GLEAP_SDK] Gleap has already been initialized.");
    }
    
    if (![Gleap sharedInstance].initialized) {
        [GleapCaptureManager removeLeftoverFiles];
    }
    [Gleap sharedInstance].initialized = YES;
    [Gleap sharedInstance].projectId = projectId;
    
    [[GleapConsoleLogHelper sharedInstance] start];
    [[GleapScreenshotListener sharedInstance] start];
    [[GleapThemeHelper sharedInstance] start];
    [[GleapSessionHelper sharedInstance] startSessionWith:^(bool success) {
        [[GleapConfigHelper sharedInstance] run];
    }];
}

+ (void)identifyUserWith:(NSString *)userId andData:(nullable GleapUserProperty *)data {
    [GleapSessionHelper.sharedInstance identifySessionWith: userId andData: data andUserHash: nil];
}

+ (void)identifyUserWith:(NSString *)userId andData:(nullable GleapUserProperty *)data andUserHash:(NSString *)userHash {
    [GleapSessionHelper.sharedInstance identifySessionWith: userId andData: data andUserHash: userHash];
}

+ (void)identifyContact:(NSString *)userId andData:(nullable GleapUserProperty *)data {
    [GleapSessionHelper.sharedInstance identifySessionWith: userId andData: data andUserHash: nil];
}

+ (void)identifyContact:(NSString *)userId andData:(nullable GleapUserProperty *)data andUserHash:(NSString *)userHash {
    [GleapSessionHelper.sharedInstance identifySessionWith: userId andData: data andUserHash: userHash];
}

+ (void)setUserJwt:(NSString *)token {
    [GleapSessionHelper.sharedInstance setUserJwt: token];
}

+ (void)setUserJwtProvider:(nullable GleapUserJwtProvider)provider {
    [GleapSessionHelper.sharedInstance setUserJwtProvider: provider];
}

+ (void)setAuthTokens:(NSDictionary<NSString *, id> *)tokens {
    [GleapSessionHelper.sharedInstance setAuthTokens: tokens];
}

+ (void)setSessionDuration:(NSInteger)milliseconds {
    GleapSessionHelper.sharedInstance.sessionDuration = milliseconds > 0 ? @(milliseconds) : nil;
}

+ (void)updateContact:(nullable GleapUserProperty *)data {
    [GleapSessionHelper.sharedInstance updateContact: data];
}

+ (void)clearIdentity {
    [GleapSessionHelper.sharedInstance clearSession];
    // The user's events would otherwise be pinged under the next session and land in its reports.
    [[GleapEventLogHelper sharedInstance] clear];
}

+ (NSDictionary *)getIdentity {
    return [GleapSessionHelper.sharedInstance.currentSession toDictionary];
}

+ (void)handlePushNotification:(NSDictionary *)notificationData {
    [GleapSessionHelper handlePushNotification: notificationData];
}

+ (BOOL)isUserIdentified {
    if (GleapSessionHelper.sharedInstance.currentSession != nil && GleapSessionHelper.sharedInstance.currentSession.userId != nil && GleapSessionHelper.sharedInstance.currentSession.userId.length > 0) {
        return YES;
    }
    return NO;
}

+ (void)setApiUrl: (NSString *)apiUrl {
    Gleap.sharedInstance.apiUrl = apiUrl;
}

+ (void)setWSApiUrl: (NSString *)wsApiUrl {
    Gleap.sharedInstance.wsApiUrl = wsApiUrl;
}

+ (void)showFeedbackButton:(BOOL)show {
    [GleapUIOverlayHelper showFeedbackButton: show];
}

+ (void)setFrameUrl: (NSString *)frameUrl {
    Gleap.sharedInstance.frameUrl = frameUrl;
}

+ (void)setRealtimeHost: (NSString *)realtimeHost {
    Gleap.sharedInstance.realtimeHost = realtimeHost;
}

+ (void)setBannerUrl: (NSString *)bannerUrl {
    Gleap.sharedInstance.bannerUrl = bannerUrl;
}

+ (void)setModalUrl: (NSString *)modalUrl {
    Gleap.sharedInstance.modalUrl = modalUrl;
}

+ (BOOL)isOpened {
    return [[GleapWidgetManager sharedInstance] isOpened];
}

+ (CGFloat)bannerHeight {
    return [GleapBanner currentBannerHeight];
}

+ (Boolean)open {
    return [[Gleap sharedInstance] startFeedbackFlow: nil withOptions: nil];
}

#pragma mark - Widget commands

/*
 Opens the widget and hands it a command. The data is only built once the widget is open,
 exactly like the commands did inline before.
 */
+ (void)openWidgetAndSend:(NSString *)name data:(NSDictionary *(^)(void))data {
    if ([Gleap open]) {
        [[GleapWidgetManager sharedInstance] sendMessageWithData: @{
            @"name": name,
            @"data": data()
        }];
    }
}

+ (void)openNewsArticle:(NSString *)articleId {
    [self openNewsArticle: articleId andShowBackButton: YES];
}

+ (void)openNewsArticle:(NSString *)articleId andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-news-article" data: ^{
        return @{ @"id": GleapObjectOrNull(articleId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)startBot:(NSString * _Nullable)botId showBackButton:(BOOL)showBackButton {
    [self openWidgetAndSend: @"start-bot" data: ^{
        return @{ @"botId": GleapObjectOrNull(botId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)startConversation:(BOOL)showBackButton {
    [Gleap startBot: @"" showBackButton: showBackButton];
}

+ (void)openConversations {
    [Gleap openConversations: false];
}

+ (void)openConversations:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-conversations" data: ^{
        return @{ @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openConversation:(NSString *)shareToken {
    [self openWidgetAndSend: @"open-conversation" data: ^{
        return @{ @"shareToken": GleapObjectOrNull(shareToken) };
    }];
}

+ (BOOL)openProtectedFileFromURL:(NSURL *)url {
    return [GleapSessionHelper.sharedInstance openProtectedFileFromURL: url];
}

+ (void)openChecklists {
    [self openChecklists: YES];
}

+ (void)openChecklists:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-checklists" data: ^{
        return @{ @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openChecklist:(NSString *)checklistId {
    [self openChecklist: checklistId andShowBackButton: YES];
}

+ (void)openChecklist:(NSString *)checklistId andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-checklist" data: ^{
        return @{ @"id": GleapObjectOrNull(checklistId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)startChecklist:(NSString *)outboundId {
    [self startChecklist: outboundId andShowBackButton: YES];
}

+ (void)startChecklist:(NSString *)outboundId andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"start-checklist" data: ^{
        return @{ @"outboundId": GleapObjectOrNull(outboundId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openNews {
    [self openNews: YES];
}

+ (void)openNews:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-news" data: ^{
        return @{ @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openFeatureRequests {
    [self openFeatureRequests: NO];
}

+ (void)openFeatureRequests:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-feature-requests" data: ^{
        return @{ @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openHelpCenterCollection:(NSString *)collectionId {
    [self openHelpCenterCollection: collectionId andShowBackButton: NO];
}

+ (void)openHelpCenterCollection:(NSString *)collectionId andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-help-collection" data: ^{
        return @{ @"collectionId": GleapObjectOrNull(collectionId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)askAI:(NSString *)question {
    [self askAI: question andShowBackButton: YES];
}

+ (void)askAI:(NSString *)question andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"ask-ai" data: ^{
        return @{ @"question": GleapObjectOrNull(question), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openHelpCenterArticle:(NSString *)articleId {
    [self openHelpCenterArticle: articleId andShowBackButton: NO];
}

+ (void)openHelpCenterArticle:(NSString *)articleId andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-help-article" data: ^{
        return @{ @"articleId": GleapObjectOrNull(articleId), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)openHelpCenter {
    [self openHelpCenter: NO];
}

+ (void)openHelpCenter:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-helpcenter" data: ^{
        return @{ @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)searchHelpCenter:(NSString *)searchTerm {
    [self searchHelpCenter: searchTerm andShowBackButton: NO];
}

+ (void)searchHelpCenter:(NSString *)searchTerm andShowBackButton:(Boolean)showBackButton {
    [self openWidgetAndSend: @"open-helpcenter-search" data: ^{
        return @{ @"term": GleapObjectOrNull(searchTerm), @"hideBackButton": @(!showBackButton) };
    }];
}

+ (void)close {
    [[GleapWidgetManager sharedInstance] closeWidgetWithAnimation: YES andCompletion:^{}];
}

+ (void)setNetworkLogsBlacklist: (NSArray *)blacklist {
    [Gleap sharedInstance].blacklist = blacklist;
}

+ (void)setNetworkLogPropsToIgnore: (NSArray *)networkLogPropsToIgnore {
    [Gleap sharedInstance].networkLogPropsToIgnore = networkLogPropsToIgnore;
}

+ (void)setEnvDataPropsToIgnore: (NSArray *)envDataPropsToIgnore {
    [GleapMetaDataHelper sharedInstance].envDataPropsToIgnore = envDataPropsToIgnore;
}

+ (void)setDisableEnvData:(Boolean)disableEnvData {
    [GleapMetaDataHelper sharedInstance].envDataDisabled = disableEnvData;
}

+ (void)setColorScheme:(NSString *)colorScheme {
    [Gleap setColorScheme: colorScheme lightBackgroundColor: nil darkBackgroundColor: nil];
}

+ (void)setColorScheme:(NSString *)colorScheme lightBackgroundColor:(nullable NSString *)lightBackgroundColor darkBackgroundColor:(nullable NSString *)darkBackgroundColor {
    [[GleapThemeHelper sharedInstance] setColorScheme: colorScheme lightBackgroundColor: lightBackgroundColor darkBackgroundColor: darkBackgroundColor];
}

/**
 * Starts a classic form flow.
 */
+ (Boolean)startClassicForm:(NSString * _Nullable)formId showBackButton:(BOOL)showBackButton {
    return [[Gleap sharedInstance] startFeedbackFlow: formId withOptions: @{
        @"hideBackButton": @(!showBackButton)
    }];
}

/**
 * Starts the specified feedback flow.
 */
+ (Boolean)startFeedbackFlow:(NSString * _Nullable)feedbackFlow showBackButton:(BOOL)showBackButton {
    return [[Gleap sharedInstance] startFeedbackFlow: feedbackFlow withOptions: @{
        @"hideBackButton": @(!showBackButton)
    }];
}

/**
    Starts a survey.
 */
+ (void)showSurvey:(NSString * _Nullable)surveyId {
    [Gleap showSurvey: surveyId andFormat: SURVEY];
}

/**
    Starts a survey with format.
 */
+ (void)showSurvey:(NSString * _Nullable)surveyId andFormat:(GleapSurveyFormat)format {
    [Gleap.sharedInstance startFeedbackFlow: surveyId withOptions: @{
        @"isSurvey": @YES,
        @"format": format == SURVEY_FULL ? @"survey_full" : @"survey",
        @"hideBackButton": @YES
    }];
}

/**
 Starts the bug reporting flow, when a Project ID has been assigned.
 */
- (Boolean)startFeedbackFlow:(NSString * _Nullable)feedbackFlow withOptions:(NSDictionary * _Nullable)options {
    return [self startFeedbackFlow: feedbackFlow withOptions: options waitForContact: YES];
}

- (Boolean)startFeedbackFlow:(NSString * _Nullable)feedbackFlow withOptions:(NSDictionary * _Nullable)options waitForContact:(BOOL)waitForContact {
    if (Gleap.sharedInstance.projectId == nil || Gleap.sharedInstance.projectId.length == 0) {
        NSLog(@"[GLEAP_SDK] Please provide a valid Gleap project TOKEN!");
        return NO;
    }

    bool isSurvey = options != nil && [options objectForKey: @"isSurvey"] != nil && [[options objectForKey: @"isSurvey"] boolValue];

    // A survey starts with the contact the app just identified or updated, not the one before it
    // (once: after the wait it starts with the session there is).
    if (isSurvey && waitForContact && [GleapSessionHelper.sharedInstance runWhenContactSettled:^{
        [self startFeedbackFlow: feedbackFlow withOptions: options waitForContact: NO];
    }]) {
        return YES;
    }

    if (GleapSessionHelper.sharedInstance.currentSession == nil) {
        NSLog(@"[GLEAP_SDK] Gleap session not ready.");
        [self recoverSessionAndRestartFlow: feedbackFlow withOptions: options];
        return NO;
    }
    
    if ([[GleapWidgetManager sharedInstance] isOpened]) {
        // Minimized for a capture that has ended without bringing it back: it comes back instead of staying away.
        [[GleapWidgetManager sharedInstance] restoreWidgetIfNoCaptureRuns];
        return NO;
    }
    
    if (isSurvey) {
        NSString *surveyFormat = [options objectForKey: @"format"];
        if (surveyFormat == nil) {
            surveyFormat = @"survey";
        }
        [[GleapWidgetManager sharedInstance] showWidgetFor: surveyFormat];
    } else {
        [[GleapWidgetManager sharedInstance] showWidget];
    }
    
    // Start a feedback flow.
    if (feedbackFlow != nil) {
        NSMutableDictionary *startFeedbackFlowData = [[NSMutableDictionary alloc] initWithDictionary: @{
            @"flow": GleapObjectOrNull(feedbackFlow)
        }];
        if (options != nil) {
            [startFeedbackFlowData addEntriesFromDictionary: options];
        }
        
        NSString *command = @"start-feedbackflow";
        if (isSurvey) {
            command = @"start-survey";
        }
        
        [[GleapWidgetManager sharedInstance] sendMessageWithData: @{
            @"name": command,
            @"data": startFeedbackFlowData,
        }];
    }
    
    return YES;
}

/**
 Attempts to restart the Gleap session when the widget is opened without one (e.g. the app was launched offline).
 On success the widget opens as requested; on failure the user gets the same offline alert the widget shows when it fails to load.
 */
- (void)recoverSessionAndRestartFlow:(NSString * _Nullable)feedbackFlow withOptions:(NSDictionary * _Nullable)options {
    // Surveys are triggered programmatically — keep failing silently for them.
    bool isSurvey = options != nil && [options objectForKey: @"isSurvey"] != nil && [[options objectForKey: @"isSurvey"] boolValue];
    if (isSurvey) {
        return;
    }

    static BOOL sessionRecoveryInProgress = NO;
    if (sessionRecoveryInProgress) {
        return;
    }
    sessionRecoveryInProgress = YES;

    [[GleapSessionHelper sharedInstance] startSessionWith:^(bool success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            sessionRecoveryInProgress = NO;
            if (success) {
                // A reload: the app hears configLoaded: and initialized only once per initialize
                // (still from here, if the config never loaded before).
                [[GleapConfigHelper sharedInstance] reload];
                [self startFeedbackFlow: feedbackFlow withOptions: options];
            } else {
                NSError *offlineError = [NSError errorWithDomain: NSURLErrorDomain code: NSURLErrorNotConnectedToInternet userInfo: nil];
                UIAlertController *alertController = [UIAlertController alertControllerWithTitle: offlineError.localizedDescription
                                                                                         message: nil
                                                                                  preferredStyle: UIAlertControllerStyleAlert];
                [alertController addAction: [UIAlertAction actionWithTitle: @"OK"
                                                                     style: UIAlertActionStyleCancel
                                                                   handler: nil]];
                UIViewController *topMostViewController = [GleapUIHelper getTopMostViewController];
                if (topMostViewController != nil) {
                    [topMostViewController presentViewController: alertController animated: YES completion:^{}];
                }
            }
        });
    }];
}

/*
 Sends a silent bug report with type
 */
+ (void)sendSilentCrashReportWith:(NSString *)description andSeverity:(GleapBugSeverity)severity andDataExclusion:(NSDictionary * _Nullable)excludeData andCompletion: (void (^)(bool success))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *bugReportPriority = @"LOW";
        if (severity == MEDIUM) {
            bugReportPriority = @"MEDIUM";
        }
        if (severity == HIGH) {
            bugReportPriority = @"HIGH";
        }
        
        GleapFeedback *feedback = [[GleapFeedback alloc] init];
        [feedback appendData: @{
            @"formData": @{
                @"description": description ?: @""
            },
            @"isSilent": @(YES),
            @"type": @"CRASH",
            @"priority": bugReportPriority,
        }];
        
        // Attach current screenshot.
        UIImage *screenshot = [GleapScreenCaptureHelper captureScreen];
        if (screenshot != nil) {
            feedback.screenshot = screenshot;
        }
        
        // Attach exclude data.
        if (excludeData != nil) {
            feedback.excludeData = excludeData;
        } else {
            feedback.excludeData = @{
                @"screenshot": @(YES),
                @"replays": @(YES),
                @"attachments": @(YES)
            };
        }
        
        // Send crash report.
        [feedback send:^(bool success, NSDictionary* data) {
            if (completion != nil) {
                completion(success);
            }
        }];
    });
}

/*
 Invoked when a shake gesture is being performed.
 */
+ (void)shakeInvocation {
    if ([GleapActivationMethodHelper isActivationMethodActive: SHAKE]) {
        [Gleap open];
    }
}

/**
 Log message to the Gleap logs
 */
+ (void)log:(NSString *)msg {
    [[GleapConsoleLogHelper sharedInstance] log: msg andLogLevel: INFO];
}

/**
 Log message with log level to the Gleap logs
 */
+ (void)log:(NSString *)msg withLogLevel:(GleapLogLevel)logLevel {
    [[GleapConsoleLogHelper sharedInstance] log: msg andLogLevel: logLevel];
}

/*
 Attaches custom data, which can be viewed in the Gleap dashboard. New data will be merged with existing custom data.
 */
+ (void)attachCustomData: (NSDictionary *)customData {
    [GleapCustomDataHelper attachCustomData: customData];
}

/*
 Clears all custom data.
 */
+ (void)clearCustomData {
    [GleapCustomDataHelper clearCustomData];
}

/*
 Sets tags that are used for new tickets created by the SDK.
 */
+ (void)setTags: (NSArray *)tags {
    [GleapTagHelper setTags: tags];
}

+ (void)setTicketAttributeWithKey:(NSString *)key value:(id)value {
    [GleapCustomDataHelper setTicketAttributeWithKey: key value: value];
}

+ (void)unsetTicketAttributeWithKey:(NSString *)key {
    [GleapCustomDataHelper unsetTicketAttributeWithKey: key];
}

+ (void)clearTicketAttributes {
    [GleapCustomDataHelper clearTicketAttributes];
}

/**
 * Attach one key value pair to existing custom data.
 */
+ (void)setCustomData: (NSString *)value forKey: (NSString *)key {
    [GleapCustomDataHelper setCustomData: value forKey: key];
}

/**
 * Registers the handler for a dashboard-defined Frontend tool.
 */
+ (void)registerAgentTool:(NSString *)name handler:(GleapAgentToolHandler)handler {
    [[GleapAgentToolHelper sharedInstance] registerAgentTool: name handler: handler];
}

/**
 * Removes one key from existing custom data.
 */
+ (void)removeCustomDataForKey: (NSString *)key {
    [GleapCustomDataHelper removeCustomDataForKey: key];
}

/**
 * Attaches a file to the bug report
 */
+ (bool)addAttachmentWithPath: (NSString *)filePath {
    return [GleapAttachmentHelper addAttachmentWithPath: filePath];
}

+ (bool)addAttachmentWithData:(NSData *)data andName:(NSString *)name {
    return [GleapAttachmentHelper addAttachmentWithData: data andName: name];
}

/**
 * Removes all attachments
 */
+ (void)removeAllAttachments {
    [GleapAttachmentHelper removeAllAttachments];
}

+ (void)setCloseWidgetOnExternalLinkOpen:(Boolean)closeWidget {
    Gleap.sharedInstance.closeWidgetOnExternalLinkOpen = closeWidget;
}

/**
 Sets the application type.
 */
+ (void)setApplicationType: (GleapApplicationType)applicationType {
    Gleap.sharedInstance.applicationType = applicationType;
}

+ (void)handleURL: (NSString *)url {
    [GleapURLHandler handleURL: url];
}

#pragma mark - Capture requests

+ (void)setCaptureEnabled:(BOOL)enabled {
    @try {
        [GleapCaptureManager sharedInstance].captureEnabled = enabled;
    } @catch (NSException *exception) {}
}

+ (void)setRemoteLogCollectionEnabled:(BOOL)enabled {
    @try {
        [GleapCaptureManager sharedInstance].remoteLogCollectionEnabled = enabled;
    } @catch (NSException *exception) {}
}

+ (void)maskView:(UIView *)view {
    @try {
        [[GleapCaptureManager sharedInstance] maskView: view];
    } @catch (NSException *exception) {}
}

+ (void)unmaskView:(UIView *)view {
    @try {
        [[GleapCaptureManager sharedInstance] unmaskView: view];
    } @catch (NSException *exception) {}
}

+ (void)setLogFlushHandler:(GleapLogFlushHandler)handler {
    @try {
        [GleapCaptureManager sharedInstance].logFlushHandler = handler;
    } @catch (NSException *exception) {}
}

@end

//
//  GleapConfigHelper.m
//  
//
//  Created by Lukas Boehler on 25.05.22.
//

#import "GleapConfigHelper.h"
#import "GleapConfigHelper+Internal.h"
#import "GleapCore.h"
#import "GleapActivationMethodHelper.h"
#import "GleapHttpTrafficRecorder.h"
#import "GleapReplayHelper.h"
#import "GleapWidgetManager.h"
#import "GleapUIOverlayHelper.h"
#import "GleapTranslationHelper.h"
#import "GleapThemeHelper.h"
#import "GleapAPIClient.h"

// A project that never chose a button position has none in its config. The button and the notifications then go to the
// bottom right, as on the web.
static NSDictionary *GleapConfigWithButtonPosition(NSDictionary *config) {
    if (![config isKindOfClass: [NSDictionary class]] || [config[@"feedbackButtonPosition"] isKindOfClass: [NSString class]]) {
        return config;
    }
    NSMutableDictionary *positioned = [config mutableCopy];
    positioned[@"feedbackButtonPosition"] = @"BOTTOM_RIGHT";
    return positioned;
}

@interface GleapConfigHelper ()
// Set by run (once per initialize) and cleared when the app has been told: configLoaded: and
// initialized are delivered once per initialize, by the first config load that succeeds, also
// when that is a reload (a session recovery after an offline start).
@property (nonatomic, assign) BOOL initializeCallbacksPending;
@end

@implementation GleapConfigHelper

/*
 Returns a shared instance (singleton).
 */
+ (instancetype)sharedInstance
{
    static GleapConfigHelper *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[GleapConfigHelper alloc] init];
    });
    return sharedInstance;
}

- (id)init {
    self = [super init];

    return self;
}

- (void)run {
    self.initializeCallbacksPending = YES;
    [self loadConfig];
}

- (void)reload {
    [self loadConfig];
}

- (void)repeatInitializeCallbacks {
    dispatch_async(dispatch_get_main_queue(), ^{
        // Not loaded yet: the pending first delivery reaches whichever delegate is set by then.
        if (self.initializeCallbacksPending || self.rawConfig == nil) {
            return;
        }
        // The config as loaded, like the first delivery (not the color scheme applied to it).
        [self notifyInitializeCallbacksWithConfig: self.rawConfig];
    });
}

- (void)loadConfig {
    NSString *path = [NSString stringWithFormat: @"/config/%@?lang=%@", Gleap.sharedInstance.projectId, GleapTranslationHelper.sharedInstance.language];
    NSMutableURLRequest *request = [GleapAPIClient requestWithMethod: @"GET" path: path identity: GleapRequestIdentityNone];
    // The shared API session answers on the main queue, so the config is applied and the app's
    // callbacks run there.
    [GleapAPIClient sendRequest: request completion:^(NSData * _Nullable data,
                                                      NSURLResponse * _Nullable response,
                                                      NSError * _Nullable error) {
        if (error == nil && data != nil) {
            NSError *e = nil;
            NSDictionary *configData = [NSJSONSerialization JSONObjectWithData: (NSData * _Nonnull)data options: NSJSONReadingMutableContainers error: &e];
            if (e == nil && [configData isKindOfClass: [NSDictionary class]]) {
                [self configureGleapWithConfig: configData];
                return;
            }
        }
        
        NSLog(@"[GLEAP_SDK] Gleap auto-configuration failed. Please check your Project ID and internet connection.");
    }];
}

- (void)configureGleapWithConfig: (NSDictionary *)data {
    NSDictionary *config = GleapConfigWithButtonPosition([data objectForKey: @"flowConfig"]);
    NSDictionary *projectActions = [data objectForKey: @"projectActions"];
    
    if (config == nil || projectActions == nil) {
        return;
    }
    
    // Keep the server config to re-theme it whenever the color scheme changes.
    self.rawConfig = config;
    self.config = [[GleapThemeHelper sharedInstance] applyToConfig: config];
    self.projectActions = projectActions;
    
    // Follow the app's interface style if the dashboard asks for "auto".
    [[GleapThemeHelper sharedInstance] start];
    
    // Network config
    if ([config objectForKey: @"networkLogPropsToIgnore"] != nil && [[config objectForKey: @"networkLogPropsToIgnore"] isKindOfClass:[NSArray class]]) {
        GleapHttpTrafficRecorder.sharedRecorder.networkLogPropsToIgnore = [config objectForKey: @"networkLogPropsToIgnore"];
    }
    
    if ([config objectForKey: @"networkLogBlacklist"] != nil && [[config objectForKey: @"networkLogBlacklist"] isKindOfClass:[NSArray class]]) {
        GleapHttpTrafficRecorder.sharedRecorder.blacklist = [config objectForKey: @"networkLogBlacklist"];
    }
    
    // An explicit Gleap.stopNetworkRecording wins over the dashboard, also when the config is reloaded.
    if ([config objectForKey: @"enableNetworkLogs"] != nil && [[config objectForKey: @"enableNetworkLogs"] boolValue] == YES) {
        [GleapHttpTrafficRecorder.sharedRecorder startRecordingUnlessStoppedByApp];
    }
    
    // Replay config
    if ([config objectForKey: @"replaysInterval"] != nil) {
        int interval = [[config objectForKey: @"replaysInterval"] intValue];
        if (interval > 0) {
            [GleapReplayHelper sharedInstance].timerInterval = interval;
        }
    }
    
    if ([config objectForKey: @"enableReplays"] != nil && [[config objectForKey: @"enableReplays"] boolValue]) {
        [[GleapReplayHelper sharedInstance] start];
    } else {
        [[GleapReplayHelper sharedInstance] stop];
    }
    
    // Activation methods.
    if ([GleapActivationMethodHelper useAutoActivationMethods]) {
        NSMutableArray * activationMethods = [[NSMutableArray alloc] init];
        if ([config objectForKey: @"activationMethodShake"] != nil && [[config objectForKey: @"activationMethodShake"] boolValue] == YES) {
            [activationMethods addObject: @(SHAKE)];
        }
        if ([config objectForKey: @"activationMethodScreenshotGesture"] != nil && [[config objectForKey: @"activationMethodScreenshotGesture"] boolValue] == YES) {
            [activationMethods addObject: @(SCREENSHOT)];
        }
        [GleapActivationMethodHelper setActivationMethods: activationMethods];
    }
    
    // Update widget config
    [[GleapWidgetManager sharedInstance] sendConfigUpdate];
    
    // Set the initial feedback button status.
    if ([GleapUIOverlayHelper sharedInstance].showButtonExternalOverwrite == NO) {
        NSString *feedbackButtonPosition = [config objectForKey: @"feedbackButtonPosition"];
        if ([feedbackButtonPosition isEqualToString: @"BUTTON_NONE"]) {
            [GleapUIOverlayHelper sharedInstance].showButton = NO;
        } else {
            [GleapUIOverlayHelper sharedInstance].showButton = YES;
        }
    }
    
    // Update notification UI components.
    [GleapUIOverlayHelper updateUI];
    
    // A reload (e.g. after a language change or a session recovery) only swaps the config
    // content once the app has been told the SDK loaded its config and initialized.
    if (!self.initializeCallbacksPending) {
        return;
    }
    self.initializeCallbacksPending = NO;
    [self notifyInitializeCallbacksWithConfig: config];
}

- (void)notifyInitializeCallbacksWithConfig:(NSDictionary *)config {
    // Config loaded delegate
    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(configLoaded:)]) {
        [Gleap.sharedInstance.delegate configLoaded: config];
    }

    // Send initialization done callback.
    if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(initialized)]) {
        [Gleap.sharedInstance.delegate initialized];
    }
}

- (void)refreshColorScheme {
    NSDictionary *rawConfig = self.rawConfig;
    if (rawConfig == nil) {
        return;
    }
    
    NSDictionary *config = [[GleapThemeHelper sharedInstance] applyToConfig: rawConfig];
    // The scheme changes the palette (background, UI and header colors), the
    // logo, the header background image and the composer glow.
    if (config == self.config || [config isEqualToDictionary: self.config]) {
        return;
    }
    self.config = config;
    
    // Update widget config
    [[GleapWidgetManager sharedInstance] sendConfigUpdate];
    [[GleapWidgetManager sharedInstance].gleapWidget updateThemeColors];
    
    // Update notification UI components.
    [GleapUIOverlayHelper updateUI];
    
    // Recolor a showing modal.
    [[GleapUIOverlayHelper sharedInstance].uiOverlayViewController.modal sendModalData];
}

- (int)getButtonX {
    if (_config != nil && [_config objectForKey: @"buttonX"] != nil) {
        return [[_config objectForKey: @"buttonX"] intValue];
    }
    
    return 20;
}

- (int)getButtonY {
    if (_config != nil && [_config objectForKey: @"buttonY"] != nil) {
        return [[_config objectForKey: @"buttonY"] intValue];
    }
    
    return 20;
}

@end

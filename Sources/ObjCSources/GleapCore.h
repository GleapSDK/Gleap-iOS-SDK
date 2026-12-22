//
//  GleapCore.h
//  Gleap
//
//  Created by Lukas on 13.01.19.
//  Copyright © 2019 Gleap. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "GleapUserProperty.h"
#import "GleapAction.h"
#import "GleapAgentToolHelper.h"

NS_ASSUME_NONNULL_BEGIN

typedef enum activationMethodTypes { NONE, SHAKE, SCREENSHOT } GleapActivationMethod;
typedef enum bugSeverityTypes { LOW, MEDIUM, HIGH } GleapBugSeverity;
typedef enum gleapLogLevel { INFO, WARNING, ERROR } GleapLogLevel;
typedef enum applicationType { NATIVE, REACTNATIVE, FLUTTER, CORDOVA, CAPACITOR } GleapApplicationType;
typedef enum surveyFormat { SURVEY, SURVEY_FULL } GleapSurveyFormat;

/**
 * Called before the SDK collects logs for a capture request. Hand over buffered logs (for example with
 * attachExternalData:) and then call `done`, from any thread. The SDK waits at most 500 ms for `done`.
 */
typedef void (^GleapLogFlushHandler)(void (^done)(void));
// Fetches a fresh identity token (see setUserJwtProvider:) and passes it to `completion`, or nil when that failed.
typedef void (^GleapUserJwtProvider)(void (^completion)(NSString * _Nullable token));

@protocol GleapDelegate <NSObject>
@optional
- (void) feedbackFlowStarted: (NSDictionary *)feedbackAction;
- (void) feedbackSent: (NSDictionary *)data;
- (void) outboundSent: (NSDictionary *)data;
- (void) feedbackSendingFailed: (NSDictionary *)data;
- (void) initialized;
- (void) customActionCalled:(NSString *)customAction;
- (void) customActionCalled:(NSString *)customAction withShareToken:(nullable NSString *)shareToken;
- (void) configLoaded: (NSDictionary *)config;
- (void) notificationCountUpdated: (int)count;
- (void) widgetOpened;
- (void) widgetClosed;
- (void) registerPushMessageGroup: (NSString *)pushMessageGroup;
- (void) unregisterPushMessageGroup: (NSString *)pushMessageGroup;
- (void) onToolExecution: (NSDictionary *)toolExecution;
- (void) openExternalLink: (NSURL *)url;
/**
 * The space an inline banner takes at the top of the window changed, in points from the top of the
 * window (the banner covers the status bar, so this includes the safe area). Called with the height
 * when an inline banner is shown or resized and with 0 when it closes. Floating banners report 0:
 * they float above the app by design. Move your content down by this height to keep it uncovered.
 */
- (void) bannerHeightChanged: (CGFloat)height;
@required
@end

@interface Gleap : NSObject

/**
 * Returns the shared instance of Gleap.
 * @author Gleap
 *
 * @return The shared instance of Gleap.
 */
+ (instancetype)sharedInstance;

/**
 * Auto-configures the Gleap SDK from the remote config.
 * @author Gleap
 *
 * @param projectId The Project ID of your project (formerly called "SDK key" or "API key"; existing
 * keys keep working unchanged). Find it in the Gleap dashboard under Settings → Project → General.
 */
+ (void)initializeWithProjectId: (NSString *)projectId;

/**
 * Deprecated alias of `initializeWithProjectId:` (Swift: `initialize(withProjectId:)`); the value is
 * the same, so it keeps working.
 * @author Gleap
 *
 * @param token The Project ID of your project (formerly called "SDK key" or "API key").
 */
+ (void)initializeWithToken: (NSString *)token __attribute__((deprecated("Use initializeWithProjectId: (Swift: initialize(withProjectId:)) instead. The value is the same.")));

/**
 * Shows the survey with ID.
 * @author Gleap
 *
 * @param surveyId The ID of the survey
 */
+ (void)showSurvey:(NSString * _Nullable)surveyId;
+ (void)showSurvey:(NSString * _Nullable)surveyId andFormat:(GleapSurveyFormat)format;

/**
 * Show the Gleap widget.
 * @author Gleap
 *
 */
+ (Boolean)open;

/**
 * Show the news list.
 * @author Gleap
 *
 */
+ (void)openNews;
+ (void)openNews:(Boolean)showBackButton;

/**
 * Close widget on external link open.
 * @author Gleap
 *
 */
+ (void)setCloseWidgetOnExternalLinkOpen:(Boolean)closeWidget;

/**
 * Sets an x and y offset for the notification container view.
 * @author Gleap
 *
 * @param offsetX The X offset of the notification container.
 * @param offsetY The Y offset of the notification container.
 */
+ (void)setNotificationContainerOffsetX: (int)offsetX y: (int)offsetY;

/**
 * Open the checklists overview.
 * @author Gleap
 *
 */
+ (void)openChecklists;
+ (void)openChecklists:(Boolean)showBackButton;

/**
 * Opens the conversation overview.
 * @author Gleap
 *
 */
+ (void)openConversations;
+ (void)openConversations:(Boolean)showBackButton;

/**
 * Open a checklist.
 * @author Gleap
 *
 */
+ (void)openChecklist:(NSString *)checklistId;
+ (void)openChecklist:(NSString *)checklistId andShowBackButton:(Boolean)showBackButton;

/**
 * Start a new checklist.
 * @author Gleap
 *
 */
+ (void)startChecklist:(NSString *)outboundId;
+ (void)startChecklist:(NSString *)outboundId andShowBackButton:(Boolean)showBackButton;

/**
 * Disable in-app notifications.
 * @author Gleap
 *
 */
+ (void)setDisableInAppNotifications:(Boolean)disableInAppNotifications;

/**
 * Open a conversation.
 * @author Gleap
 *
 */
+ (void)openConversation:(NSString *)shareToken;

/**
 * Opens the conversation of a protected file from an emailed file link.
 * With "Protect new files" on (Settings → Security → Conversation files), email replies link
 * attachments to your customer application URL with a `gleapFile` query parameter. Pass that URL
 * (for example from a universal link) here. The conversation opens once a signed identity
 * (`setUserJwt:`) gave the session file access; the link alone grants nothing.
 * @author Gleap
 *
 * @param url The link that opened the app.
 * @return YES if the URL carries a Gleap file reference.
 */
+ (BOOL)openProtectedFileFromURL:(NSURL *)url;

/**
 * Show a news article.
 * @author Gleap
 *
 */
+ (void)openNewsArticle:(NSString *)articleId;
+ (void)openNewsArticle:(NSString *)articleId andShowBackButton:(Boolean)showBackButton;

/**
 * Show the feature requests.
 * @author Gleap
 *
 */
+ (void)openFeatureRequests;
+ (void)openFeatureRequests:(Boolean)showBackButton;

/**
 * Show the help center.
 * @author Gleap
 *
 */
+ (void)openHelpCenter;
+ (void)openHelpCenter:(Boolean)showBackButton;

/**
 * Registers the handler for a Frontend tool defined on your AI agent in the
 * Gleap dashboard. The agent calls the handler with the configured parameters
 * and waits for the result passed to the completion block (NSString or a JSON
 * object, which gets stringified).
 * @author Gleap
 *
 * @param name The tool's runtime name as defined on the AI agent.
 * @param handler The handler to execute the tool. Call the completion block exactly once with the result.
 */
+ (void)registerAgentTool:(NSString *)name handler:(GleapAgentToolHandler)handler;

/**
 * Show the help center collection.
 * @author Gleap
 *
 */
+ (void)openHelpCenterCollection:(NSString *)collectionId andShowBackButton:(Boolean)showBackButton;
+ (void)openHelpCenterCollection:(NSString *)collectionId;

/**
 * Show the help center article.
 * @author Gleap
 *
 */
+ (void)openHelpCenterArticle:(NSString *)articleId;
+ (void)openHelpCenterArticle:(NSString *)articleId andShowBackButton:(Boolean)showBackButton;

/**
 * Search the help center.
 * @author Gleap
 *
 */
+ (void)searchHelpCenter:(NSString *)searchTerm;
+ (void)searchHelpCenter:(NSString *)searchTerm andShowBackButton:(Boolean)showBackButton;

/**
 * Ask AI a question.
 * @author Gleap
 *
 */
+ (void)askAI:(NSString *)question;
+ (void)askAI:(NSString *)question andShowBackButton:(Boolean)showBackButton;

/**
 * Close the Gleap widget.
 * @author Gleap
 *
 */
+ (void)close;

/**
 * Starts a classic form flow.
 * @author Gleap
 *
 */
+ (Boolean)startClassicForm:(NSString * _Nullable)formId showBackButton:(BOOL)showBackButton;

/**
 * Start a feedback flow.
 * @author Gleap
 *
 */
+ (Boolean)startFeedbackFlow:(NSString * _Nullable)feedbackFlow showBackButton:(BOOL)showBackButton;

/**
 * Start empty conversation.
 * @author Gleap
 *
 */
+ (void)startConversation:(BOOL)showBackButton;

/**
 * Start the bot with the given id.
 * @author Gleap
 *
 */
+ (void)startBot:(NSString * _Nullable)botId showBackButton:(BOOL)showBackButton;

/**
 * Set the visibility of the feedback button.
 * @author Gleap
 *
 */
+ (void)showFeedbackButton:(BOOL)show;

/**
 * Sends a silent crash report.
 * @author Gleap
 *
 */
+ (void)sendSilentCrashReportWith:(NSString *)description andSeverity:(GleapBugSeverity)severity andDataExclusion:(NSDictionary * _Nullable)excludeData andCompletion: (void (^)(bool success))completion;

/**
 * Logs a message to the Gleap activity log
 * @author Gleap
 *
 * @param msg The logged message
 */
+ (void)log:(NSString *)msg;

/**
 * Handles a push notification tap.
 * @author Gleap
 *
 * @param notificationData The push notification data.
 */
+ (void)handlePushNotification:(NSDictionary *)notificationData;

/**
 * Logs a message with a given log level to the Gleap activity log
 * @author Gleap
 *
 * @param msg The logged message
 */
+ (void)log:(NSString *)msg withLogLevel:(GleapLogLevel)logLevel;

/**
 * Updates a session's identity.
 * @author Gleap
 *
 * @param userId The user ID of the the user (can be an email as well)
 * @param data The updated user data.
 * @deprecated Use identifyContact instead. 
 */
+ (void)identifyUserWith:(NSString *)userId andData:(nullable GleapUserProperty *)data DEPRECATED_MSG_ATTRIBUTE("Use identifyContact instead.");

/**
 * Updates a session's identity.
 * @author Gleap
 *
 * @param userId The user ID of the the user (can be an email as well)
 * @param data The updated user data.
 * @param userHash The user hash of older integrations (they keep working). New integrations sign in
 * with `setUserJwt:`.
 * @deprecated Use identifyContact instead.
 */
+ (void)identifyUserWith:(NSString *)userId andData:(nullable GleapUserProperty *)data andUserHash:(NSString *)userHash DEPRECATED_MSG_ATTRIBUTE("Use identifyContact instead.");

/**
 * Identifies a guest as user, as an unsigned contact. To sign the user in, use `setUserJwt:`.
 * @author Gleap
 *
 * @param userId The user ID of the the user (can be an email as well)
 * @param data The updated user data.
 */
+ (void)identifyContact:(NSString *)userId andData:(nullable GleapUserProperty *)data;

/**
 * Identifies a guest as user with a user hash. Older integrations that pass a user hash keep
 * working; new integrations sign in with `setUserJwt:`. See Upgrade to identity tokens:
 * https://docs.gleap.ai/en/articles/16752008-upgrade-to-identity-tokens
 * @author Gleap
 *
 * @param userId The user ID of the the user (can be an email as well)
 * @param data The updated user data.
 * @param userHash The user hash created on your server (older integrations).
 */
+ (void)identifyContact:(NSString *)userId andData:(nullable GleapUserProperty *)data andUserHash:(NSString *)userHash;

/**
 * Signs the user in with an identity token: an HS256 JWT your backend signs with an identity key
 * (Settings → Security → Customer identity → Identity keys).
 * The token is the whole identify: its `userId` (or `user_id`) claim names the user and every other
 * claim lands on the contact as signed data; no other contact field is sent and no separate identify
 * call is needed. Call it after login and on every app start of a logged-in user; call
 * `clearIdentity` on logout. The token is kept in memory only and sent again whenever it changes.
 * A token that is not a JWT (three base64url parts), has no user id or is longer than 4096 characters
 * is refused with a log line and nothing is sent.
 * See https://docs.gleap.ai/en/articles/709-customer-identity
 * @author Gleap
 *
 * @param token The identity token (JWT) from your backend.
 */
+ (void)setUserJwt:(NSString *)token;

/**
 * Sets the function that fetches a fresh identity token from your backend. Gleap calls it when the
 * server answers that the token expired (and retries once with the new token), and before it renews
 * the file access or replays the identify when the token expires within 5 minutes. One call at a time;
 * a call that does not answer within 10 seconds counts as failed, and after a failure Gleap waits
 * 30 seconds before it asks again. It is also asked once per app launch to sign the session again
 * when the server reports Signed mode without a valid grant and no token was passed to `setUserJwt:`
 * (the token is kept in memory only, so a relaunch has none); its token is then sent like one passed
 * to `setUserJwt:`. Pass nil to the completion when fetching failed (nothing is sent). Can be set
 * before or after `initializeWithProjectId:`. `clearIdentity` keeps the provider. Pass nil to remove it.
 * @author Gleap
 *
 * @param provider Fetches the token and calls the completion with it (or nil).
 */
+ (void)setUserJwtProvider:(nullable GleapUserJwtProvider)provider;

/**
 * Stores per-user tokens on the signed contact that your API tools may send to your backend on this
 * user's behalf (`{{session.authTokens.<name>}}`). Each call replaces the named tokens; `NSNull` as the
 * value removes a token. Names start with a letter and use letters, digits, `_` and `-` (at most 40
 * characters). Needs a signed identity (`setUserJwt`). Kept in memory only and sent again after the
 * next signed identify on a new session; `clearIdentity` drops them.
 * @author Gleap
 *
 * @param tokens The tokens by name: an NSString, or NSNull to remove one.
 */
+ (void)setAuthTokens:(NSDictionary<NSString *, id> *)tokens;

/**
 * Caps how long a signed session lasts: the grant a signed identify returns expires after this many
 * milliseconds, or at the project's session maximum when that is shorter. Sent with every identify;
 * set it before `setUserJwt`. Pass 0 to use the project's maximum.
 * @author Gleap
 *
 * @param milliseconds The session duration in milliseconds.
 */
+ (void)setSessionDuration:(NSInteger)milliseconds;

/**
 * Updates the current contact data.
 * @author Gleap
 *
 * @param data The updated user data.
 */
+ (void)updateContact:(nullable GleapUserProperty *)data;

/**
 * Clears a user session, its identity token and auth tokens. Call it on logout. The JWT provider
 * stays set.
 * @author Gleap
 */
+ (void)clearIdentity;

/**
 * Returns the user's identity.
 * @author Gleap
 */
+ (NSDictionary *)getIdentity;

/**
 * Returns the user's identity state.
 * @author Gleap
 */
+ (BOOL)isUserIdentified;

/**
 * Prefills the widget form with data.
 * @author Gleap
 *
 * @param data The data you want to prefill the form with.
 */
+ (void)preFillForm: (NSDictionary *)data;

/**
 * Sets tags that are used for new tickets created by the SDK.
 * @author Gleap
 *
 * @param tags The tags array to set
 */
+ (void)setTags: (NSArray *)tags;

/**
 * Sets the value of a ticket attribute.
 * @author Gleap
 *
 * @param value The value you want to add
 * @param key The key of the attribute
 */
+ (void)setTicketAttributeWithKey:(NSString *)key value:(id)value;

/**
 * Unsets the value of a ticket attribute.
 * @author Gleap
 *
 * @param key The key you want to unset.
 */
+ (void)unsetTicketAttributeWithKey:(NSString *)key;

/**
 * Clears all ticket attributes.
 * @author Gleap
 */
+ (void)clearTicketAttributes;

/**
 * Attaches custom data, which can be viewed in the Gleap dashboard. New data will be merged with existing custom data.
 * @author Gleap
 *
 * @param customData The data to attach to a bug report.
 */
+ (void)attachCustomData: (NSDictionary *)customData;

/**
 * Attach one key value pair to existing custom data.
 * @author Gleap
 *
 * @param value The value you want to add
 * @param key The key of the attribute
 */
+ (void)setCustomData: (NSString *)value forKey: (NSString *)key;

/**
 * Removes one key from existing custom data.
 * @author Gleap
 *
 * @param key The key of the attribute
 */
+ (void)removeCustomDataForKey: (NSString *)key;

/**
 * Clears all custom data.
 * @author Gleap
 */
+ (void)clearCustomData;

/**
 * Sets the data region of your Gleap project. This must be called BEFORE initializing the SDK.
 * Supported regions are "eu" (default) and "us" (case-insensitive). Unknown regions are ignored.
 * Sets the api url, the websocket api url and the realtime host at once. The frame, banner and modal urls are global and stay unchanged.
 * A manual setter (setApiUrl, setWSApiUrl, setRealtimeHost) called after setRegion overrides that single host.
 * @author Gleap
 *
 * @param region The data region ("eu" or "us").
 */
+ (void)setRegion: (NSString *)region;

/**
 * Sets a custom api url.
 * @author Gleap
 *
 * @param apiUrl The custom api url.
 */
+ (void)setApiUrl: (NSString *)apiUrl;

/**
 * Sets a custom websocket api url.
 * @author Gleap
 *
 * @param wsApiUrl The custom websocket api url.
 */
+ (void)setWSApiUrl: (NSString *)wsApiUrl;

/**
 * Sets a custom frame url.
 * @author Gleap
 *
 * @param frameUrl The custom frame url.
 */
+ (void)setFrameUrl: (NSString *)frameUrl;

/**
 * Sets a custom realtime host (hostname only, without protocol or path).
 * @author Gleap
 *
 * @param realtimeHost The custom realtime host.
 */
+ (void)setRealtimeHost: (NSString *)realtimeHost;

/**
 * Sets a custom banner url.
 * @author Gleap
 *
 * @param bannerUrl The custom banner url.
 */
+ (void)setBannerUrl: (NSString *)bannerUrl;

/**
 * Sets a custom modal url.
 * @author Gleap
 *
 * @param modalUrl The custom modal url.
 */
+ (void)setModalUrl: (NSString *)modalUrl;

/**
 * Disables the console logging (stdout, stderr and the unified log). Logs added with Gleap.log are still sent.
 * This must be called BEFORE initializing the SDK.
 * @author Gleap
 *
 */
+ (void)disableConsoleLog;

/**
 * Deprecated: console output is now captured in debug and release builds alike. Kept for compatibility, has no effect.
 * @author Gleap
 *
 */
+ (void)enableDebugConsoleLog;

/**
 * Sets the current user interface language.
 * @author Gleap
 *
 * @param language The 2 or 4 digit ISO code language to set
 */
+ (void)setLanguage: (NSString *)language;

/**
 * Logs a custom event
 * @author Gleap
 *
 * @param name Name of the event
 *
 */
+ (void)logEvent: (NSString *)name;

/**
 * Logs a custom event with data
 * @author Gleap
 *
 * @param name Name of the event
 * @param data Data passed with the event.
 *
 */
+ (void)logEvent: (NSString *)name withData: (NSDictionary *)data;

/**
 * Logs a custom event
 * @author Gleap
 *
 * @param name Name of the event
 *
 */
+ (void)trackEvent: (NSString *)name;

/**
 * Logs a custom event with data
 * @author Gleap
 *
 * @param name Name of the event
 * @param data Data passed with the event.
 *
 */
+ (void)trackEvent: (NSString *)name withData: (NSDictionary *)data;

/**
 * Attaches a file to the bug report
 * @author Gleap
 *
 * @param filePath The file to attach to the bug report
 */
+ (bool)addAttachmentWithPath: (NSString *)filePath;

/**
 * Attaches a file to the bug report
 * @author Gleap
 *
 * @param data The data to attach to the bug report
 * @param name The filename including the file extension
 */
+ (bool)addAttachmentWithData: (NSData *)data andName: (NSString *)name;

/**
 * Attaches external data to all feedback items.
 * @author Gleap
 *
 * @param data The external data to attach to the bug report
 */
+ (void)attachExternalData: (NSDictionary *)data;

/**
 * Removes all attachments
 * @author Gleap
 */
+ (void)removeAllAttachments;

/**
 * Returns the widget state
 * @author Gleap
 */
+ (BOOL)isOpened;

/**
 * The space the shown inline banner takes at the top of the window, in points (0 when none is
 * shown). The same value bannerHeightChanged: reports, for code that starts listening later.
 * @author Gleap
 */
+ (CGFloat)bannerHeight;

/**
 * Starts network recording. Logs every NSURLSession request of the app: completion handler,
 * delegate-based (Alamofire, Apollo, Moya, AFNetworking, ...) and Swift async/await APIs.
 * Also started automatically when network logs are enabled in the dashboard.
 * @author Gleap
 *
 */
+ (void)startNetworkRecording;

/**
 * Deprecated: every NSURLSession is logged once recording runs. Same as startNetworkRecording.
 * @author Gleap
 *
 * @param configuration ignored
 *
 */
+ (void)startNetworkRecordingForSessionConfiguration:(NSURLSessionConfiguration *)configuration;

+ (void)setNetworkLogsBlacklist: (NSArray *)blacklist;

+ (void)setNetworkLogPropsToIgnore: (NSArray *)networkLogPropsToIgnore;

/**
 * Sets the env data props to ignore. These keys (e.g. deviceName) are removed from the env data before a ticket is sent.
 * Each call replaces the previous list, an empty array resets it.
 * @author Gleap
 *
 * @param envDataPropsToIgnore The env data keys to ignore.
 */
+ (void)setEnvDataPropsToIgnore: (NSArray *)envDataPropsToIgnore;

/**
 * Disables the env data. While disabled, no env data is collected at all.
 * @author Gleap
 *
 * @param disableEnvData YES to stop collecting env data, NO to collect it again.
 */
+ (void)setDisableEnvData:(Boolean)disableEnvData;

/**
 * Sets the widget color scheme. "auto" follows the app's interface style (incl. overrideUserInterfaceStyle) and switches live,
 * "light" / "dark" force a scheme; any other value is treated as "auto". Until it is called, the color scheme set in the
 * dashboard applies; afterwards this one overrides it.
 * Only takes effect when "Adapt to dark / light mode" is enabled in the dashboard; otherwise the widget keeps its normal colors.
 * Light mode uses the dashboard colors, dark mode the dark colors set in the dashboard (header, UI color, background);
 * a dark color that is not set keeps the normal one. Dark mode also uses the dark logo, header background image and composer
 * glow set in the dashboard. Without dark colors the widget keeps its normal colors, also in dark mode. Button colors are
 * unchanged.
 * Can be called before or after initialize.
 * @author Gleap
 *
 * @param colorScheme "auto", "light" or "dark" (anything else means "auto").
 */
+ (void)setColorScheme:(NSString *)colorScheme;

/**
 * Sets the widget color scheme with custom light / dark backgrounds (#rrggbb). nil keeps the dashboard's color.
 * Like setColorScheme:, any value other than "auto", "light" or "dark" is treated as "auto".
 * Only takes effect when "Adapt to dark / light mode" is enabled in the dashboard.
 * @author Gleap
 *
 * @param colorScheme "auto", "light" or "dark" (anything else means "auto").
 * @param lightBackgroundColor The background used in light mode.
 * @param darkBackgroundColor The background used in dark mode (instead of the dashboard's dark background).
 */
+ (void)setColorScheme:(NSString *)colorScheme lightBackgroundColor:(nullable NSString *)lightBackgroundColor darkBackgroundColor:(nullable NSString *)darkBackgroundColor;

+ (void)handleURL: (NSString *)url;

/**
 * Stops network recording. Wins over the dashboard setting (also when the config is loaded again)
 * until startNetworkRecording is called.
 * @author Gleap
 *
 */
+ (void)stopNetworkRecording;

/**
 * Enables or disables screenshots and screen recordings of the app for capture requests ("Show me the issue").
 * When a workflow, an AI agent or a teammate asks the user for a screenshot or a recording, the widget
 * minimizes itself on the user's tap and shows a capture bar above the app. The SDK draws the app's own
 * windows (no system prompt, no ReplayKit); Gleap's own UI and the keyboard are never part of it, masked
 * views and secure text fields are blacked out. Recordings show a red indicator while they run and are
 * only sent after the user confirms them in a preview.
 * Enabled by default. When disabled, the widget offers to upload a file instead.
 * @author Gleap
 *
 * @param enabled NO to turn screenshots and recordings off.
 */
+ (void)setCaptureEnabled:(BOOL)enabled;

/**
 * Enables or disables collecting logs when the support team (a workflow, an AI agent or a teammate) asks for
 * them. The logs are what a bug report contains: console and network logs, custom data, environment data,
 * custom events and, when asked for and enabled in the dashboard, the replay. Collected in the background,
 * without a user action. Enabled by default. When disabled, log requests are answered as not supported
 * and no logs are attached to screenshots or recordings the user sends.
 * @author Gleap
 *
 * @param enabled NO to turn log collection off.
 */
+ (void)setRemoteLogCollectionEnabled:(BOOL)enabled;

/**
 * Blacks out a view (for example one that shows personal data) in bug report screenshots, app replays, and the
 * screenshots and screen recordings of capture requests. Secure text fields, one-time code and card number fields
 * are masked automatically.
 * The SDK keeps a weak reference: the mask ends with the view, or with unmaskView:.
 * @author Gleap
 *
 * @param view The view to mask.
 */
+ (void)maskView:(UIView *)view;

/**
 * Stops masking a view masked with maskView:.
 * @author Gleap
 *
 * @param view The view to show again.
 */
+ (void)unmaskView:(UIView *)view;

/**
 * Sets a handler that is called before logs are collected for a capture request, so a wrapper SDK (React
 * Native, Flutter, Capacitor) can hand over the logs it buffers. The handler must call `done` (from any
 * thread); the SDK waits at most 500 ms. Pass nil to remove it.
 * @author Gleap
 *
 * @param handler The flush handler.
 */
+ (void)setLogFlushHandler:(nullable GleapLogFlushHandler)handler;

// Helper
+ (void)setApplicationType: (GleapApplicationType)applicationType;
+ (void)setActivationMethods: (NSArray *)activationMethods;
+ (NSArray *)getActivationMethods;
+ (BOOL)isActivationMethodActive: (GleapActivationMethod)activationMethod;
+ (void)shakeInvocation;
+ (void)setAutoActivationMethodsDisabled;
- (Boolean)startFeedbackFlow:(NSString * _Nullable)feedbackFlow withOptions:(NSDictionary * _Nullable)options;

/// The Project ID the SDK was initialized with (formerly called "SDK key" or "API key").
@property (nonatomic, retain) NSString* projectId;
/// Deprecated alias of `projectId`.
@property (nonatomic, retain) NSString* token __attribute__((deprecated("Use projectId instead.")));
@property (nonatomic, retain) NSString* apiUrl;
@property (nonatomic, retain) NSString *wsApiUrl;
@property (nonatomic, retain, nullable) NSString* realtimeHost;
@property (nonatomic, retain) NSString* frameUrl;
@property (nonatomic, retain) NSString* bannerUrl;
@property (nonatomic, retain) NSString* modalUrl;
@property (atomic, retain) NSArray* blacklist; // read on the thread of every logged request
@property (nonatomic, retain) NSArray *networkLogPropsToIgnore;
@property (nonatomic, assign) int initialized;
@property (nonatomic, assign) bool closeWidgetOnExternalLinkOpen;
@property (nonatomic, assign) int notificationViewOffsetY;
@property (nonatomic, assign) int notificationViewOffsetX;
@property (nonatomic, assign) GleapApplicationType applicationType;
@property (nonatomic, weak) id <GleapDelegate> delegate;

@end

NS_ASSUME_NONNULL_END

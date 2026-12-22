## 20.0.1
No changes in this SDK. The version moves together with the other Gleap SDKs.

## 20.0.0
All Gleap SDKs move to 20.0.0 together. There are no breaking changes: updating from 19.x needs no code changes.

Changed: console logs in reports also mask a value named only `token`, such as `token=abc123` or `{"token":"abc123"}`. Lines such as `Unexpected token: }`, `token: 5` and `Failed to get token: IOException` stay readable.

Fixed: a password, token or other secret printed from a Swift optional, such as `password: Optional("...")`, is masked. Before, its value stayed readable.

Fixed: the chat button and the notifications show at the bottom right when the project has no button position saved, as on the web. Before, the button stuck to the left edge.

## 19.13.0
Added: the Swift package builds for Mac Catalyst apps; links open in the default browser there.

Added: reports carry more device context: memory, CPU cores and load, thermal state, network type, orientation, light or dark mode, time zone and app state. Each field can be left out with `envDataPropsToIgnore`.

Changed: console logs in reports mask passwords, tokens, API keys, authorization headers, JWTs and private keys as `[REDACTED]`, with the same rules as every other Gleap SDK.

Changed: network logs mask 16 credential headers (such as `Authorization` and `Cookie`) and credential URL parameters (such as `token`, `password` and `api_key`, also in the fragment), and drop `user:password@` from URLs. A cut JSON body that held an ignored field is sent as `[body redacted]`.

Changed: a blacklisted URL is matched without regard to case and is not recorded at all.

Changed: the privacy manifest declares the free disk space reason (`7D9E.1`) and the device ID; the free disk space is read only for reports the user sends.

Fixed: views masked with `Gleap.maskView`, and password, one-time code and card number fields, are black in bug report screenshots, session replays and silent crash reports too. Before, only the screenshots and recordings your team asked for hid them.

Fixed: `os_log` and `Logger` messages, and `print` in Flutter apps, reach reports and tickets sent from the Messenger again; time limits stopped reading the unified log before its first entry. Lines that iOS itself logs are left out.

Fixed: crashes on unexpected data from the Messenger, a banner, a push notification or an in-app notification.

Fixed: events logged before `clearIdentity` are no longer sent with the next user's session.

Fixed: session replays restart after Control Center, an alert or Face ID, not only after the app was in the background.

Fixed: a survey that never appeared no longer closes the next widget when its load time runs out.

Fixed: banner and modal pages talk to the app only from their own origin, and a link to another site opens outside the page.

Fixed: screenshots of very large screens are scaled down instead of failing, and text fields with the iOS 17 credit card content types are masked.

Fixed: a replay frame of zero size no longer crashes (it is skipped); the replay frame and the fallback screen capture use `UIGraphicsImageRenderer` instead of the deprecated `UIGraphicsBeginImageContext` calls, with the same size, scale and transparency as before.

Fixed: the screenshot in a bug form shows the app without the chat button. Session replays keep it, and everything else in the picture stays as it is.

Fixed: VoiceOver finds the chat button: it is a button with a name (the project's button text, otherwise "Open support chat") and reads the unread count.

Fixed: a banner that finished loading while the widget was open appeared over the app during a requested screenshot or recording, and the picture showed a black box in place of the chat button. Nothing of Gleap shows while its widget is open now.

Fixed: a banner no longer appears before its content has loaded, a modal no longer comes back while it closes, and the classic button stays hidden while message cards are shown.

Changed: a protected file whose name has an extension opens without asking iOS for its type first, which was slow right after the system started.

## 19.12.0
All Gleap SDKs now share one version number; this release follows 19.5.1. It is not on CocoaPods trunk, which is read-only since December 2, 2026: use Swift Package Manager, or `pod 'Gleap', :git => 'https://github.com/GleapSDK/Gleap-iOS-SDK.git', :tag => '19.12.0'` in your Podfile.

App version on the contact. Session start and a session the Messenger hands over now also send the app's version and build (`app: { version, build }` from `CFBundleShortVersionString` and `CFBundleVersion`), so audience rules in the dashboard can target contacts by the app version they run ("App version newer than 2.9.0"). Identify does not send it. Nothing else changes for the app; servers that do not know the field ignore it.

Added: reply buttons under a chat message's notification. A proactive chat message that carries buttons (`data.buttons`, at most three) shows them as pills in a row under its in-app notification card, on the launcher's side and wrapping to further lines. Close removes the card; a link button opens its http(s) address the way other external links open (the delegate's `openExternalLink:` or Safari) and removes the card; a reply or workflow button sends the answer to the conversation (`POST /v3/shared/outbound-buttons/answer`, 8 second timeout), then removes the card and opens the conversation, also when the answer failed. Malformed buttons, unknown actions and reply or workflow buttons without a conversation are not drawn. A server that sends no buttons changes nothing. An answer that returns after a logout is dropped: it never opens the previous contact's conversation.

Changed: notification cards show the whole message. A chat message's card shows the full text when the server sends it (`fullText`, line breaks kept) instead of a two-line preview, and ends with an ellipsis after 15 lines, or after the lines that fit when the screen is lower (a phone held sideways); a sender without a picture shows their initials. The message, news and checklist cards take the project's border radius itself, a slightly stronger hairline and one softer shadow.

Changed: a news notification shows the article's preview text under its title, as the web widget does (two lines; the sender when the article has no text), and a long title wraps to three lines instead of being cut after one.

Fixed: notification cards are drawn again when the app rotates, a foldable opens or closes, or its window is resized, so a card no longer runs off the screen. The feedback button and the cards keep out of a bar on one side of the screen (the status column of a foldable iPhone) in every orientation.

Protected conversation files open in the app. Projects with authenticated conversation files serve them from `files.gleap.io/af/<id>` (`files.us.gleap.ai` in the US), readable only with the session's file session. The Messenger asks the app to open such a file (`open-protected-file`, offered only to SDKs whose `session-update` announces `capabilities.openProtectedFile`): the SDK downloads it with the file session as its only credential (no other header, no cookies, no cache, no redirect, and only from the files host of the configured region), keeps it under `Caches/gleap-files` and shows it in QuickLook over the Messenger, where the share button saves it (Files, AirDrop, …). The file is deleted when QuickLook closes, when the next file is downloaded and on `clearIdentity`. A file opened while the file session is renewing (after the app was in the background) opens once the renewal is answered. Links in the Messenger to a protected file (`open-url`, a tapped link) open the same way instead of in Safari, where they were refused; a `blob:` URL from the Messenger is ignored instead of closing the Messenger. The SDK now links QuickLook and UniformTypeIdentifiers. Apps without protected files see no change.

A logout while a session answer was being handled could bring the user who logged out back: the SDK checked for the logout and stored the session in two steps. The check and the store are now one step under one lock, for the answers to identify, session start, contact updates and the widget's session handover; an answer that loses to a logout is dropped, and the next session is a fresh guest. A logout now ends the session before it unregisters its push group and revokes its file access, so a session stored just before the logout is cleaned up too. A session field the server sends as null or with another type is left out instead of stored, so `isUserIdentified` no longer crashes on a null user id.

## 19.5.1
Documentation only: README, package description and doc comments name the Project ID (Settings → Project → General) and sign users in with `setUserJwt`. No code changes.

## 19.5.0
Project ID: the key the SDK is initialized with is now called the Project ID everywhere (SDK docs, README, dashboard). The value is the same, so every existing key keeps working and nothing has to change. New: `Gleap.initialize(withProjectId:)` (Objective-C `initializeWithProjectId:`) and the `projectId` property. `initialize(withToken:)` / `initializeWithToken:` and the `token` property stay as deprecated aliases (a compiler deprecation warning, no runtime log). Log lines say "Project ID" instead of "API key".

The JWT provider restores a signed session after a relaunch. `setUserJwt` keeps the token in memory only, so after a relaunch the SDK holds the session but no token, and the provider was only asked when a token expired. Now, when the session answer says the project runs Signed (`identity.mode: 'signed'`, `signed: false`) for an identified session that has no grant (missing, or expired and dropped by the server's answer), no token or user hash is at hand and a provider is set, the SDK asks the provider once per app launch and sends its token through the normal `setUserJwt` path. That identify is the one signed identify of the session (never a loop); the provider's rules still apply (one call at a time, 10 second timeout, 30 second pause after a failure); a nil token sends nothing; a logout, an identify of the app or a grant arriving while the provider runs drops its token; a token for another user goes through the `identity_mismatch` recovery. `setUserJwtProvider` called after the session answer runs the same check, so the provider works whether it is set before or after `initialize`.

## 19.4.0
Customer identity: `Gleap.setUserJwt(_:)` identifies the user with one HS256 JWT signed by your backend. The SDK reads `userId` (or `user_id`) from the payload without checking the signature and sends the identify with the token as the user hash and no other contact fields; a token that is not three base64url parts, has no user id or is longer than 4096 characters is refused with a log line and nothing is sent. The token stays in memory only and is sent again whenever it says something new (another claim or key), even when nothing else did; a token re-minted for the same user and data (only iat/exp/nbf/jti differ) is not sent again. `Gleap.setUserJwtProvider(_:)` fetches a fresh token when the server answers `token_expired` (the identify is retried once) and before a file access renewal when the token expires within 5 minutes; one call at a time, 10 second timeout, 30 second pause after a failure. An identify refused with `token_expired` or `token_invalid` keeps the identity and the session (a warning is logged); `signature_required` and other refusals start over as a guest as before (`signature_required` now logs why). `Gleap.setAuthTokens(_:)` stores per-user tokens for API tools on the signed contact (`POST /sessions/auth-tokens`, `NSNull` removes one), keeps them in memory and sends them again after a signed identify on a new session. `clearIdentity` drops the token and the auth tokens; the provider stays.

Signed sessions: a signed identify (identity token or user hash) answers with a grant (`identity.grant`), the server-signed session credential. The SDK keeps it in memory and in `NSUserDefaults` next to `gleapId` / `gleapHash` with its expiry, so an app restart stays signed until it expires, and sends it as the `Gleap-Grant` header on every request of the session it was issued to (session, identify, contact updates, events, reports, uploads, capture). The Messenger gets it as a top-level `grant` field of `session-update`, sent again whenever it changes. An identify answered without a grant drops it, `clearIdentity` drops it, and a grant about to expire is renewed by sending the last signed identify again (through the JWT provider when the token is about to expire too), at most once a minute and on return to the foreground. An identify refused with `identity_mismatch` (the session belongs to another user) drops the local session, starts a fresh visitor session and sends the identify once more; a second mismatch starts over as a guest. New: `Gleap.setSessionDuration(_:)` (milliseconds) caps the grant's lifetime and is sent with every identify.

Returning users and short sessions: when the session answer says the project runs Signed (`identity.mode: 'signed'`) and the identified session has no grant, the app's held identify (its user hash or token) is sent once per app launch and session even when nothing changed, so a returning user gets a grant; it is never repeated in a loop, and a refusal of that identify keeps the session. A grant is renewed at min(5 minutes, half its lifetime) before it expires, and a renewal held back by the once-a-minute limit runs once the minute is over. The JWT provider returning an expired token, or the token the server just refused, counts as a failure (30 second pause). The Messenger web view no longer leaves the Messenger origin (other main frame navigations open in Safari, as on Android), and session updates and other messages are only evaluated on a page of the Messenger origin.

Retries: an identify that gets no answer (offline, a server failure, 408 or 429) is sent again after 1 and 2 seconds and then on return to the foreground, and the signed identify for a returning user only counts as sent once the server answers, so a user who launches offline still gets a grant. A session answer without a grant while the SDK holds one (the server rejected it, for example after a secret rotation) drops it from memory and `NSUserDefaults` and sends the held identify once for a new grant. A grant renewal that fails is tried again every 60 seconds while the app is active, so the grant does not lapse mid-session.

## 19.3.1
The widget can switch the user to another contact after the "Verify email" workflow step confirmed their email (`adopt-session`). The SDK first asks the server to confirm the handed-over session, adopts it only when the server answers with that session, and never replaces a user your app identified. The session update to the widget now announces this capability. No public API changes.

## 19.3.0
Inline banners can push the app content down instead of covering it. The new `GleapDelegate` method `bannerHeightChanged:` reports the space an inline banner takes at the top of the window, in points from the top edge (the banner covers the status bar, so the safe area is included): the height when the banner is shown or resized (also on rotation) and 0 when it closes or is replaced. Floating banners report 0. `Gleap.bannerHeight` returns the current value for code that starts listening later. The Flutter SDK uses it for `GleapBannerArea`.

## 19.2.4
No iOS changes; released to keep the native SDK versions in sync (Android 19.2.4 fixes how the realtime socket connects and closes).

## 19.2.3
The realtime socket opens and closes far less often and closes cleanly. The SDK closed it without a close code (the server saw 1005) and reconnected on every session start and every identify, even for the same user, so an app start opened and dropped several sockets. It now closes with 1000 when it replaces a socket and 1001 when the app stays in the background, and opens a socket only when the session's channel changes, 1.5 seconds after the last request, so a session start followed by an identify opens one. After an error it reconnects with backoff (2 s doubling to 60 s, ±20 %) instead of every 5 seconds, and waits while the device is offline. In the background the socket closes after a 10 second grace and reconnects when the app returns to the foreground; an app launched in the background opens none. The ping timer only runs while a socket is open. The podspec and `Package.swift` now link the `Network` framework. No public API changes.

## 19.2.2
Form reports no longer freeze the app: the report's console log (the unified log, read through OSLogStore, which can take seconds in a busy app such as a React Native one) was collected on the main thread after the screenshot upload. The widget froze with no loading state after Submit and the thank-you screen came seconds later. The unified log is now read in the background and left out when it is not ready within 1 second; the captured stdout/stderr, `Gleap.log` and wrapper logs are always included. Applies to widget reports and `sendSilentCrashReport`.

## 19.2.1
Surveys: questions asking for the email, name or phone of an identified contact are skipped (with the Surveys 2.0 "Skip when known" option). Surveys started while an `identify` or `updateContact` request is in flight wait for it (at most 5 seconds), so they start with the identified contact.
Surveys load off screen and are presented once they have something to show, at the latest 1.2 seconds after they start. A survey with nothing left to ask closes without anything ever being visible, and fires neither `widgetOpened` nor `widgetClosed`. Card surveys now fade in when presented. A survey page that fails to load before it is shown closes silently. Other widget opens are unchanged.

## 19.2.0
Surveys 2.0: `feedbackSent:` and `outboundSent:` now fire when a Surveys 2.0 survey is completed (the survey saves its own answers and reports completion as `outbound-sent`; until now only `flow-started` was handled). `feedbackSent:` gets `{formData: <answers by key>, type: "SURVEY"}`, the same shape as a sent legacy survey; `outboundSent:` gets `outboundId`, `outbound` and `formData` plus `surveyId`, `responseId`, `endingId` and `status: "completed"`. The `outbound-<id>-submitted` event is tracked as for legacy surveys, and a response is reported once per app session even if the survey reports it again. The SDK announces `surveyCallbacks: true` in `config-update`, so the widget no longer sends it the legacy fallback. Callback answer values are Surveys 2.0 values (rating 1 to 5, priority as a choice id); migrated surveys keep their legacy field names.
Server-triggered surveys (ping and WebSocket actions) now pass `resume`, `resumeData` and `outboundAction` to the survey, like the JavaScript SDK, so a resumed survey keeps its answers. A survey action without a format no longer crashes; it defaults to `survey`.
Card surveys dim the strip under the keyboard too, following the keyboard's frame and animation, so the app no longer shows undimmed below the survey while typing.
All widget web views of an app session share one private (non-persistent) website data store, so a survey reopened in the same session keeps its answers so far. Nothing is written to disk, and the store is replaced when the Gleap user changes (`clearIdentity`, another user), so drafts never reach the next user.

## 19.1.0
Capture requests ("show me the issue"): when a workflow, an AI agent or a teammate asks the customer for a screenshot or a screen recording in a conversation, the customer answers from the card in the widget and the SDK captures the app itself, without ReplayKit, a system prompt or any new permission. A small dark bar appears over the app (the customer can drag it anywhere; it remembers where it was put) with Capture or Start, and while recording only a red dot, the time and a round Stop. Screenshots include every visible window of the app (never Gleap's own UI or the keyboard) and open in the widget's markup editor. Recordings are H.264 MP4 videos at about 4 frames per second, up to 3 minutes, leave out the time the app spent in the background and are shown in a dark preview (Retake, Send) before they are uploaded. Secure text fields, one-time-code and card-number fields and views passed to `Gleap.maskView(_:)` are blacked out in every screenshot and frame, also while they animate; when a mask can't be placed, the whole window is blacked out. Every text in the bar and the preview comes from the widget's translations.
Logs requests: workflows, AI agents and teammates can collect the app's console logs, network logs, custom data, environment data and events in the background, the same data a bug report carries. The SDK takes the request from its socket or the ping answer, uploads the logs once (gzipped) and tries a failing upload three times before reporting it failed.
New: `Gleap.setCaptureEnabled(_:)` (off: the widget only offers a file upload), `Gleap.setRemoteLogCollectionEnabled(_:)` (off: logs requests are answered as unsupported and captures are sent without logs), `Gleap.maskView(_:)` / `Gleap.unmaskView(_:)` and `Gleap.setLogFlushHandler(_:)`, which the React Native, Flutter and Capacitor SDKs use to hand over their buffered logs first.
Videos in conversations play inline in the widget. Replay frames are kept as small JPEGs instead of full-resolution screenshots (about 13 KB instead of 12 MB each; the upload format is unchanged). Flutter views are drawn at their real frame in screenshots. The privacy manifest declares Customer Support data. The podspec links AVFoundation, CoreMedia, CoreVideo and libz.

## 19.0.0
Protected conversation files ("Require authenticated file access" in the project settings) now work in the iOS widget. A verified `identifyContact` (with a user hash) gives the session a short-lived file access token, which the SDK keeps in memory only, passes to the widget and renews 5 minutes before it expires and when the app becomes active again. `identifyContact` is sent even when the user data is unchanged if the project requires file access and the token is missing, so identify on every app start. `clearIdentity` revokes the token on the server. An identify that is answered after `clearIdentity` no longer restores the logged-out user. Renewing the token does not re-register the push group or log a new session start.
New `Gleap.openProtectedFile(from:)` (`openProtectedFileFromURL:`) opens the conversation of an emailed file link (`?gleapFile=…`) once the session has file access.

Added dark / light mode support for the widget. The widget colors now follow the color scheme set in the dashboard (`colorScheme`: default, auto, light, dark) or at runtime:
`Gleap.setColorScheme("auto")` follows the app's interface style (the system appearance, or the app's own `overrideUserInterfaceStyle`) and switches live when it changes. `"light"` / `"dark"` force a scheme; any other value is treated as `"auto"`. Until `setColorScheme` is called, the dashboard setting applies. `setColorScheme` only takes effect when "Adapt to dark / light mode" is enabled in the dashboard; otherwise the widget keeps its normal colors.
Light mode uses the widget colors from the dashboard. Dark mode uses the dark colors set in the dashboard (header colors, UI color and background); a dark color that is not set keeps the normal one. Dark mode also uses the dark logo, header background image and composer glow set in the dashboard. Without dark colors the widget keeps its normal colors, also in dark mode. The backgrounds can be overridden via `Gleap.setColorScheme("auto", lightBackgroundColor: "#ffffff", darkBackgroundColor: "#121212")`. Button colors are unchanged. The widget, its loading screen, notifications and modals follow the scheme, including ones that are already showing.
Can be called before or after `initialize`.

Network logs now cover every NSURLSession request of the app. Until now only requests created with a completion handler were logged, so Swift async/await (`URLSession.data(for:)`, `upload(for:from:)`, `bytes(for:)`) and delegate-based clients such as Alamofire, Moya, Apollo or AFNetworking were missing unless their session configuration was registered with `startNetworkRecording(for:)`, which is no longer needed (it now behaves like `startNetworkRecording()`). Each request is logged with method, URL, request headers and body, status, response headers, duration and, for failures and cancellations, the error. Response bodies are kept for completion handler and delegate-based requests; async/await hands the data to the caller internally, so those requests are logged without the response body. Text bodies are kept up to 150 KB (longer ones are truncated and marked), binary and streaming bodies (images, `text/event-stream`) are replaced by a marker instead of being held in memory. Requests are timed from their start, the log keeps the last 30 requests (was 10) and requests still running when a report is sent show up as pending. The SDK's own requests to Gleap no longer take up the log, and bodies passed to `uploadTask(with:from:)` are included. The Gleap Moya plugin is no longer needed; while it is still installed, requests it attaches that the SDK logged itself are left out, so nothing is listed twice.

Network log filtering (`networkLogPropsToIgnore` from the dashboard and `Gleap.setNetworkLogPropsToIgnore`) now matches header names case-insensitively, removes keys at any depth of JSON bodies (a prop with dots such as `user.password` also removes that path) and removes matching form fields and URL query parameters. In a JSON body that no longer parses because it was cut at the 150 KB limit, the values of those keys are replaced by `[REDACTED]`. The values of the `Authorization`, `Proxy-Authorization`, `Cookie` and `Set-Cookie` headers are always replaced by `[REDACTED]`. Network logs attached by the React Native, Flutter and Capacitor SDKs go through the same filters and are sent even when native recording is off.

Console logs capture the app's stdout and stderr again, now on iOS 15+ and in debug builds too: `print()`, `NSLog` (which the unified log only stores as `<private>`) and anything else written to the standard streams, while the output still reaches the Xcode console. os_log / Logger messages are read from the unified log as before, but now the most recent ones (the reader kept the oldest 300 entries since launch), with errors and faults marked as errors and `<private>` placeholders left out. `Gleap.enableDebugConsoleLog()` is no longer needed. Log dates are UTC with milliseconds, independent of the device's calendar and 12/24-hour setting (a non-Gregorian calendar produced dates the server dropped). Conversations always include the captured console output, even when reading the unified log takes longer than the widget waits. Inside the Capacitor SDK, Capacitor's own copies of the WebView console (`⚡️  [log] - ...`) are left out, since the Capacitor plugin records the WebView console itself. Data attached by the React Native, Flutter and Capacitor SDKs is now read and written under a lock (a report built while a wrapper attached new logs could crash).

Reports only count as sent once the server accepted them. A report the server rejects (for example because it is too large) now calls `feedbackSendingFailed` and shows the error in the widget, where it used to call `feedbackSent` and `outboundSent` for a ticket that was never created. When the server is momentarily overloaded (503), a report and its uploads are sent once more after the delay the server asks for (at most 5 seconds). An attachment upload that was rejected, or whose answer does not list every uploaded file, no longer crashes the app; the report is sent without the attachments.

A failed request no longer costs the user their identity. When a session start, `identify` or `updateContact` met an overloaded server or a server error, or `updateContact` was refused (for example because the request was too large), the SDK could delete the stored guest or user identity, so the user continued as a new guest without their conversations. Only an answer that contains a session replaces the stored identity now. An `identify` the server refuses with an error (for example because of a wrong user hash) still starts a new guest session, as before.

Custom actions from banners now reach the app the same way as those from modals: `customActionCalled(_:withShareToken:)` when the delegate implements it, otherwise `customActionCalled(_:)`. A banner action used to crash apps whose delegate implements `customActionCalled(_:)` (the Flutter plugin) and never reached apps that only implement the two-argument version (React Native, Capacitor).

A closed widget, banner or modal is released again, together with its web view and web content process. Each one used to stay in memory until the app quit, because its web view kept it alive.

The realtime connection no longer reconnects every 5 seconds after the session changed (for example after `identify`), and all connections share one URL session instead of creating a new one per attempt. Realtime messages are now handled on the main queue, like the answers to the event stream.

The event pings (`/sessions/ping`, which deliver `trackEvent`s, page views and session starts) could flood the API when it was overloaded: every timer tick sent another ping while earlier ones were still unanswered, each ping carried the whole queue, the events of a ping that failed (429, 5xx, timeout) were lost, and the queue had no limit. Pings now only go out with a session and one at a time, give up after 15 s without an answer (30 s in total), and carry the oldest 100 events or about 256 KB at most; the rest follows right after the ping was delivered. After a 408, a 429, a 5xx or a network error the events stay queued (any other error answer, e.g. 400 or 413, drops them, so they cannot hold back the queue) and the next ping waits 3 s, then 6, 12, 24, 48 and at most 60 s (±20 % jitter), or longer when the answer has a `Retry-After` (seconds or an HTTP date, up to 5 minutes). Any 2xx answer delivers exactly the events it carried (events tracked in the meantime wait for the next ping) and brings back the normal interval. The queue keeps at most 500 events; a session start is kept and the oldest other events make room. An event whose data cannot be sent as JSON is dropped instead of holding back the others. An error answer no longer resets the notification badge to 0.

Replays keep recording after the app returns from the background or the config is loaded again; until now they stopped for good the first time either happened.

Restarting the session (for example on `identify`) no longer adds another page tracking timer each time.

`identifyContact` (and `identifyUserWith`) without user data and `updateContact(nil)` no longer crash; the header always declared the data optional.

Opening the widget before the app has a window to show it on no longer leaves the SDK thinking the widget is open, which blocked every later attempt to open it and kept the feedback button hidden.

Links in modals that are not web links (`tel:`, `sms:`, links into other apps) no longer crash the app; they open in the app that handles them.

The widget, banners and modals only accept messages from their own page: the main frame of the configured frame, banner or modal URL. Content embedded in help articles, news or banners (for example a third-party iframe) can no longer open links, run custom actions or agent tools, or send tickets through the SDK.

Banners only grant camera and microphone access without asking to their own page; any other origin gets the system prompt. They used to grant it to any origin, including embedded third-party content.

Custom data, ticket attributes, tags, attachments, prefilled form data, the session and the commands waiting for the widget are now read and written under a lock, so they can be changed from any thread (as the wrappers do) while a report is built or the widget opens; this could crash with "Collection was mutated while being enumerated".

`configLoaded` and `initialized` now arrive on the main thread, once per `initialize` call. A session recovery (opening the widget after an offline start) no longer reports them a second time; if the config had not loaded before, the recovery reports them instead. Calling `initialize` again with the same API key, as a reloaded JavaScript context does (a React Native reload or over-the-air update, a Capacitor WebView reload), no longer starts another session or loads the config again: once the config has loaded, the delegate set at that point gets `configLoaded` with the loaded config and then `initialized`; before that, the first config load reports to it. With a different key the SDK starts over as before.

`openChecklist`, `startChecklist` and `sendSilentCrashReport` no longer crash when an Objective-C caller passes nil for the checklist id, the description or the completion block.

Touches and motion events (such as a shake) that reach the app's window are now passed on along the responder chain, to the application and its delegate. The SDK's `UIWindow` category used to handle them without passing them on.

A feedback button that is created again (for example after the app switched its key window) no longer gets a layout constraint that ties the button to itself.

The SDK no longer adds a second feedback button when the config arrives while it is still setting up its overlay. The extra button sat underneath the real one without a notification badge, and stayed on screen after `showFeedbackButton(false)` hid the real one.

`stopNetworkRecording()` now wins over the dashboard's network logs setting until `startNetworkRecording()` is called. The SDK started recording again whenever it loaded the config anew (after `setLanguage` with another language or when the session was recovered), without calling `configLoaded`, so the React Native and Flutter SDKs could not stop it again.

## 18.1.0
Added control over the env data (device, OS, screen, locale and battery details shown under the Env data tab of a ticket) the SDK collects:
`Gleap.setEnvDataPropsToIgnore(["deviceName", "batteryLevel"])` removes individual env data keys from every ticket and conversation before it is sent. Each call replaces the previous list; an empty array resets it.
`Gleap.setDisableEnvData(true)` stops collecting env data entirely (tickets arrive with an empty Env data tab); `Gleap.setDisableEnvData(false)` turns it back on.
Both can be called before or after `initialize` and apply to the next ticket. The per-form "Exclude data → Env data" switch in the dashboard keeps working as before.

## 18.0.0

* **Breaking:** minimum deployment target is now iOS 15.0 (Xcode 27 no longer builds for anything lower).
Added data regions: `Gleap.setRegion("us")` (call before `initialize`) points the SDK at the US data region by setting the api url, the websocket api url and the realtime host at once. The default region stays `eu`, existing integrations are unaffected.
Added `setRealtimeHost`, `setBannerUrl` and `setModalUrl` to customize the remaining hosts. Manual setters called after `setRegion` override that single host.
The realtime host is now passed to the widget with the session update (`realtimeHost`), matching the JavaScript SDK.
The static widget hosts (frame, banner & modal url) are global and are not changed by `setRegion`.

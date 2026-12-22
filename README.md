# Gleap iOS SDK

![Gleap iOS SDK Intro](https://raw.githubusercontent.com/GleapSDK/Gleap-iOS-SDK/main/Resources/GleapHeaderImage.png)

Add AI-native customer support, live chat, in-app bug reporting, a help center and surveys to your iOS apps with [Gleap](https://www.gleap.ai). Gleap is an Intercom alternative for software teams that connects customer conversations and feedback with product development.

[SDK documentation](https://docs.gleap.ai/en/articles/434-ios-sdk-setup) · [Website](https://www.gleap.ai) · [Plans and pricing](https://www.gleap.ai/pricing)

## Docs & Examples

Checkout our [documentation](https://docs.gleap.ai/en/articles/434-ios-sdk-setup) for full reference.


## Installation with Swift Package Manager

The [Swift Package Manager](https://www.swift.org/package-manager/) is a tool for automating the distribution of Swift code and is integrated into the swift compiler. Gleap supports installation with Swift Package Manager.

To get started, open your Xcode project and select File > Add packages...

Now you need to paste the following Package URL to the search bar in the top right corner. Hit enter to confirm.

**Package URL:**
```
https://github.com/GleapSDK/Gleap-iOS-SDK
```

Now confirm with add package. The Gleap SDK is almost installed successfully.
Let's carry on with the initialization 🎉

![Gleap iOS SDK for Swift Package Manager](https://raw.githubusercontent.com/GleapSDK/Gleap-iOS-SDK/main/Resources/GleapSwiftPackageManager.png)

## Installation with CocoaPods

Open a terminal window and navigate to the location of the Xcode project for your app.

**Create a Podfile if you don't have one:**

```
$ pod init
```

**Open your Podfile and add:**

```
pod 'Gleap', :git => 'https://github.com/GleapSDK/Gleap-iOS-SDK.git', :tag => '19.13.0'
```

CocoaPods trunk is read-only since December 2, 2026, so a plain `pod 'Gleap'` only finds 19.5.1 and older. The line above takes the SDK from GitHub; change the tag to the version you want. Swift Package Manager is the recommended setup.

**Save the file and run:**

```
$ pod install
```

This creates an .xcworkspace file for your app. Use this file for all future development on your application.

The Gleap SDK is almost installed successfully.
Let's carry on with the initialization 🎉

Open your XCode project (.xcworkspace) and open your App Delegate (AppDelegate.swift)


**Import the Gleap SDK**

Import the Gleap SDK by adding the following import below your other imports.

**Swift**

```
import Gleap
```

**Objective-C**

```
@import Gleap;
```

**Initialize the SDK**

The last step is to initialize the Gleap SDK by adding the following Code to the end of the ```applicationDidFinishLaunchingWithOptions``` delegate:

**Swift**

```
Gleap.initialize(withProjectId: "YOUR_PROJECT_ID")
```

**Objective-C**

```
[Gleap initializeWithProjectId: @"YOUR_PROJECT_ID"];
```

Your Project ID is in the [Gleap dashboard](https://app.gleap.ai) under **Settings → Project → General**. It used to be called "SDK key" or "API key": the value is the same, so existing keys keep working. `Gleap.initialize(withToken:)` still works too but is deprecated.

## Data regions

Gleap projects are hosted in the EU by default. If your project lives in the US data region, set the region **before** initializing the SDK:

**Swift**

```
Gleap.setRegion("us")
Gleap.initialize(withProjectId: "YOUR_PROJECT_ID")
```

**Objective-C**

```
[Gleap setRegion: @"us"];
[Gleap initializeWithProjectId: @"YOUR_PROJECT_ID"];
```

`setRegion` accepts `"eu"` (default) or `"us"` (case-insensitive) and sets all regional hosts at once. Unknown regions are ignored.

| Region | API url | WebSocket api url | Realtime host |
|--------|---------|-------------------|---------------|
| `eu` (default) | `https://api.eu.gleap.ai` | `wss://ws.eu.gleap.ai` | `sockets.eu.gleap.ai` |
| `us` | `https://api.us.gleap.ai` | `wss://ws.us.gleap.ai` | `sockets.us.gleap.ai` |

**Order matters:** call `setRegion` first, then any manual setter (`setApiUrl`, `setWSApiUrl`, `setRealtimeHost`), then `initialize`. A manual setter called after `setRegion` overrides that single host.

The static widget hosts are global and are not changed by `setRegion`: the frame url (`messenger-app.gleap.io/appnew`), the banner & modal urls (`outboundmedia.gleap.io`). They can be customized with `setFrameUrl`, `setBannerUrl` and `setModalUrl`.

## Env data

With every ticket the SDK sends env data (device model, OS version, screen size, locale, battery state, …), shown under the **Env data** tab in Gleap. To leave out individual keys, pass them to `setEnvDataPropsToIgnore`; to stop collecting env data entirely, use `setDisableEnvData`:

**Swift**

```
Gleap.setEnvDataPropsToIgnore(["deviceName", "batteryLevel"])
Gleap.setDisableEnvData(true)
```

**Objective-C**

```
[Gleap setEnvDataPropsToIgnore: @[@"deviceName", @"batteryLevel"]];
[Gleap setDisableEnvData: YES];
```

Both can be called at any time and apply to the next ticket. Each `setEnvDataPropsToIgnore` call replaces the previous list, an empty array resets it. `setDisableEnvData(false)` turns the collection back on.

## Dark mode

The widget colors follow the color scheme set in the dashboard. To set it from the app, use `setColorScheme`. It only takes effect when "Adapt to dark / light mode" is enabled in the dashboard; otherwise the widget keeps its normal colors. `auto` follows the app's interface style (including `overrideUserInterfaceStyle`) and switches live, `light` / `dark` force a scheme; any other value is treated as `auto`. Until `setColorScheme` is called, the dashboard setting applies:

**Swift**

```
Gleap.setColorScheme("auto")
Gleap.setColorScheme("dark", lightBackgroundColor: nil, darkBackgroundColor: "#121212")
```

**Objective-C**

```
[Gleap setColorScheme: @"auto"];
[Gleap setColorScheme: @"dark" lightBackgroundColor: nil darkBackgroundColor: @"#121212"];
```

Light mode uses the widget colors from the dashboard, dark mode the dark colors set in the dashboard (header colors, UI color and background); a dark color that is not set keeps the normal one. Dark mode also uses the dark logo, header background image and composer glow set in the dashboard. Without dark colors the widget keeps its normal colors, also in dark mode. The `lightBackgroundColor` / `darkBackgroundColor` parameters (#rrggbb) override the background of the respective scheme. Button colors are unchanged. Can be called before or after `initialize`.

## Inline banners

Inline banners (the banner style set in the Gleap dashboard) are shown at the top of the window and cover the status bar. To keep your content below them, implement `bannerHeightChanged:` in your `GleapDelegate` and move your content down by the height (points from the top of the window, status bar included; 0 when no inline banner is shown, floating banners stay at 0). `Gleap.bannerHeight` returns the current value.

```swift
func bannerHeightChanged(_ height: CGFloat) {
    contentTopConstraint.constant = max(height - view.safeAreaInsets.top, 0)
}
```

Without it nothing changes: banners overlay the app as before.

## Customer identity (JWT)

### Sign in with an identity token

Your backend signs an HS256 JWT with an identity key from Settings → Security → Customer identity → Identity keys (put the key id in the `kid` header; the secret never leaves your server). The `userId` claim is required. Optional claims: `email`, `name`, `company` (`{ id, name }`), `plan`, and provider ids such as `stripeCustomerId`. Set `exp` to at most one hour. Everything in the token lands on the contact as signed data the app cannot change. Pass the token to `setUserJwt` after login and on every app start of a logged-in user; no separate identify call is needed. `setUserJwt` keeps the token in memory only. `setUserJwtProvider` fetches a fresh token when it expires, and also signs the session again after a relaunch: when the server reports Signed mode without a valid grant and no token was passed to `setUserJwt`, the provider is asked once per app launch and its token is sent like one passed to `setUserJwt` (a nil token sends nothing). The provider can be set before or after `Gleap.initialize(withProjectId:)`. `setAuthTokens` hands Kai your own API tokens for this user. Call `clearIdentity` on logout. See [Customer identity](https://docs.gleap.ai/en/articles/709-customer-identity) and [iOS SDK user identity](https://docs.gleap.ai/en/articles/435-ios-sdk-user-identity).

**Swift**

```swift
// After login and on every app start of a logged-in user
Gleap.setUserJwt(token)

// Called when the token has expired or is about to, and once per launch to restore a
// signed session when no token was passed; pass nil when it failed
Gleap.setUserJwtProvider { completion in
    MyBackend.fetchGleapToken { token in
        completion(token)
    }
}

// Optional: tokens API tools may use to call your backend as this user (NSNull() removes one)
Gleap.setAuthTokens(["backend": accessToken])

// On logout
Gleap.clearIdentity()
```

**Objective-C**

```objc
// After login and on every app start of a logged-in user (token from your backend)
[Gleap setUserJwt: token];

[Gleap setUserJwtProvider: ^(void (^completion)(NSString * _Nullable token)) {
    [MyBackend fetchGleapToken: ^(NSString *token) {
        completion(token);
    }];
}];

// On logout
[Gleap clearIdentity];
```

`Gleap.identifyContact(_:andData:)` without a token identifies an unsigned contact.

### Older integrations

Older integrations that pass a user hash to `identifyContact` keep working while "Accept legacy user hash" stays on in the project's security settings; see [Upgrade to identity tokens](https://docs.gleap.ai/en/articles/16752008-upgrade-to-identity-tokens).

## Protected conversation files

With "Protect new files" (Settings → Security → Conversation files, see [Authenticated conversation files](https://docs.gleap.ai/en/articles/710-authenticated-conversation-files)), conversation files can only be opened by agents and by the verified customer the conversation belongs to. The SDK supports it without extra setup, as long as the app identifies the customer with a signed identity on every app start (`Gleap.setUserJwt`; older integrations that pass a user hash work too).

A signed identify gives the session a short-lived file access token (15 minutes). The SDK keeps it in memory only, hands it to the widget and renews it while the app is in use. `clearIdentity` revokes it. Guests and contacts identified without a signed identity see "Sign in to view" instead of the file.

Email replies link attachments to your customer application URL with a `gleapFile` query parameter. If that URL opens your app (for example as a universal link), pass it to Gleap; the conversation opens once the customer is identified:

**Swift**

```
Gleap.openProtectedFile(from: url)
```

**Objective-C**

```
[Gleap openProtectedFileFromURL: url];
```

## Releasing

1. Set the version in `Gleap.podspec` (`s.version`), `SDK_VERSION` in `Sources/ObjCSources/GleapMetaDataHelper.h` and the tag in the CocoaPods line of this README, and rename the `## Unreleased` section of `CHANGELOG.md` to `## X.Y.Z`. All Gleap SDKs share one version number.
2. Merge, then `git tag X.Y.Z && git push origin X.Y.Z`.

The `Release` workflow checks that the tag matches the podspec and the CHANGELOG, runs the tests and creates the GitHub release. Swift Package Manager resolves the tag directly, and so does a Podfile with the `:git`/`:tag` line. Nothing is pushed to CocoaPods trunk, which is read-only since December 2, 2026.

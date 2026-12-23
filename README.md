# FlowConsent Mobile

FlowConsent mobile SDKs (Android & iOS) — **consent decision and proof of
consent**, with no imposed UI. You build the consent screen; the SDK gives you
a reliable decision engine, local storage, remote config, and audit-proof
tracking.

## Installation

### Android (Maven Central)

```kotlin
dependencies {
    implementation("com.flowconsent:flowconsent-android:0.3.0")
    // ready-made Compose consent screen (optional):
    implementation("com.flowconsent:flowconsent-android-compose:0.3.0")
    // or, for the pure-JVM contract engine only:
    implementation("com.flowconsent:flowconsent-core:0.3.0")
}
```

### iOS (Swift Package Manager)

```swift
dependencies: [
    .package(url: "https://github.com/BeBranded-xyz/flowconsent-mobile", exact: "0.3.0")
]
```

Targets: `FlowConsent` (iOS facade) and `FlowConsentCore` (pure-Swift contract
engine).

### Flutter and React Native

`flutter/` (package `flowconsent`) and `react-native/` (package
`@flowconsent/react-native`) wrap the native SDKs and add a ready-made consent
screen in Dart / JSX. See their README. They embed a copy of the Swift sources:
run `scripts/sync-wrappers.sh` after any change in `Sources/` (CI checks it).

## Modules

- **`:core`** — engine for the consent contract v1, pure Kotlin/JVM, zero
  embedded dependency (`org.json` is provided by Android). A faithful port of
  `@flowconsent/server-sdk`: both pass the **same** fixture set
  (`core/src/test/resources/contract-fixtures/v1.json`, vendored from the npm
  package — never edit it here).
- **`:android`** — local storage (`flowconsent_consent` in SharedPreferences),
  proof of consent via `POST /track` (`collectionMethod: mobile-sdk`), remote
  config via `GET /config` (re-consent driven by `config_hash`).
- **`:android-compose`** — ready-made consent screen in Jetpack Compose
  (`FlowConsentScreen`, `FlowConsentGate`). A separate artifact so that apps
  built with Views do not pull Compose.
- **`FlowConsentCore`** (Swift Package, target `FlowConsentCore`) — the same
  engine in pure Swift, same fixtures
  (`Tests/FlowConsentCoreTests/Resources/v1.json`).
- **`FlowConsent`** (Swift Package, target `FlowConsent`) — iOS facade,
  mirror of `:android`: local storage (`flowconsent_consent` in UserDefaults),
  proof of consent via `POST /track` (`collectionMethod: mobile-sdk`,
  `platform: ios`), remote config via `GET /config` (re-consent driven by
  `config_hash`), plus the ATT doctrine: `shouldRequestATT()` (GDPR first, ATT
  only if marketing was accepted, the prompt is never triggered by the SDK)
  and `applyATTDenial()` (ATT denied ⇒ `marketing: false` locally).

## Usage (core)

```kotlin
val decision = ConsentContract.parse(storedJson, ReadConsentOptions(
    expectedConfigHash = remoteConfig.configHash, // GET {workerUrl}/config
))
if (decision.can("analytics")) { /* ... */ }
firebaseAnalytics.setConsent(ConsentContract.toGoogleConsentMap(decision))
```

Denial by default: any degraded state (missing, unreadable, expired, config
changed) yields "everything denied" with an explicit `reason`.

## Showing the screen only where the law requires it

`GET /config` returns the visitor's **jurisdiction**, resolved server-side
from the same source as the web banner (country, opt-in / opt-out model,
whether a banner is required, maximum consent duration). The SDK uses it:

```kotlin
// Android (off the main thread)
FlowConsent.fetchRemoteConfig()
if (FlowConsent.shouldShowConsentScreen()) showYourConsentScreen()
```

```swift
// iOS
_ = try await FlowConsent.fetchRemoteConfig()
if FlowConsent.shouldShowConsentScreen() { showYourConsentScreen() }
```

- Without a valid choice the screen is shown, except where the visitor's
  country requires none (e.g. US opt-out states). Without remote config, it is
  always shown.
- A country cap shorter than 13 months (e.g. 6 months) shortens the validity of
  the stored choice.
- **QA from anywhere**: `fetchRemoteConfig(debugCountry: "DE")` (or `"US-CA"`)
  returns the rule of that country, flagged `isDebug`. Never ship it.

## Ready-made consent screen

Most consent screens fail on the same points: « Reject » hidden behind
« Customise », boxes ticked in advance, only « Accept » in colour. The
ready-made screen applies the rules of the web banner:

- « Accept all » and « Reject all » on the first level, same component, same
  size;
- nothing ticked in advance, only the categories your banner's services use;
- link to the privacy policy from the Builder's legal identity;
- texts from the Builder in the device language, then built-in texts
  (en, fr, es, de, it, pt, nl);
- closing the sheet or pressing « back » is neither consent nor refusal: the
  screen stays until the visitor chooses.

```swift
// SwiftUI (iOS 15+): shown at launch only where the law requires it
ContentView().flowConsentSheet()

// On demand, e.g. a « Manage cookies » link in your settings
.sheet(isPresented: $showPrivacy) { FlowConsentView(config: remote.raw) }
```

```kotlin
// Compose: shown at launch only where the law requires it
setContent { MyTheme { App(); FlowConsentGate() } }

// On demand
FlowConsentScreen(config = remote.raw, onDone = { showPrivacy = false })
```

The screen takes the colours and fonts of your app theme. For a fully custom
design, build your own screen on `ConsentScreenContent` (texts, categories,
legal link, `choice(acceptAll:)`, `apply(_:)`): it carries every rule above.

## Withdrawal, listeners, Firebase

- `withdrawConsent()` records a refusal and sends it as proof: withdrawing is
  as easy as giving consent (GDPR art. 7(3)).
- `addChangeListener { decision -> }` is called on every change.
- `googleConsentMap()` gives the map for Firebase `setConsent`
  (Consent Mode v2).

## WebView bridge

Pages that load the FlowConsent web banner inside your app should not ask
again. Inject the stored choice before the page runs:

```swift
if let js = FlowConsent.webViewBootstrapScript() {
    config.userContentController.addUserScript(
        WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
}
```

```kotlin
FlowConsent.webViewBootstrapScript()?.let { js ->
    WebViewCompat.addDocumentStartJavaScript(webView, js, setOf("https://your-site.com"))
}
```

The web banner reads the same v1 record and stays hidden; an outdated
`configHash` makes it ask again, as on the web.

## Demo apps

`demo-android/` (Compose) and `demo-ios/` (SwiftUI) each ship a copyable
example consent screen — they consume the SDK exactly like a client app
would, and are never published.

## Tests

```sh
gradle :core:test   # Kotlin
swift test          # Swift
```

The rule: an existing fixture is never modified. A breaking case means a
contract divergence between runtimes, to be fixed in the implementation.
The sync of the vendored fixture copies is enforced in CI by
`scripts/check-fixtures-sync.sh`.

## Distribution

One release = one `vX.Y.Z` tag, which drives both channels at once:
Maven Central (`com.flowconsent:flowconsent-core` /
`com.flowconsent:flowconsent-android`, via `release.yml`) and SPM (the tag
itself). Full procedure, prerequisites and secrets: `RELEASING.md`.

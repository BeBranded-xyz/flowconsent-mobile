# FlowConsent Mobile

FlowConsent mobile SDKs (Android & iOS) — **consent decision and proof of
consent**, with no imposed UI. You build the consent screen; the SDK gives you
a reliable decision engine, local storage, remote config, and audit-proof
tracking.

## Installation

### Android (Maven Central)

```kotlin
dependencies {
    implementation("com.flowconsent:flowconsent-android:0.1.0")
    // or, for the pure-JVM contract engine only:
    implementation("com.flowconsent:flowconsent-core:0.1.0")
}
```

### iOS (Swift Package Manager)

```swift
dependencies: [
    .package(url: "https://github.com/BeBranded-xyz/flowconsent-mobile", exact: "0.1.0")
]
```

Targets: `FlowConsent` (iOS facade) and `FlowConsentCore` (pure-Swift contract
engine).

## Modules

- **`:core`** — engine for the consent contract v1, pure Kotlin/JVM, zero
  embedded dependency (`org.json` is provided by Android). A faithful port of
  `@flowconsent/server-sdk`: both pass the **same** fixture set
  (`core/src/test/resources/contract-fixtures/v1.json`, vendored from the npm
  package — never edit it here).
- **`:android`** — local storage (`flowconsent_consent` in SharedPreferences),
  proof of consent via `POST /track` (`collectionMethod: mobile-sdk`), remote
  config via `GET /config` (re-consent driven by `config_hash`).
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

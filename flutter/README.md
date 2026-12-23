# flowconsent

FlowConsent for Flutter (Android 7+, iOS 14+): consent decision, proof of
consent and a ready-made consent screen, on top of the native SDKs.

```dart
await FlowConsent.configure(
  licenseCode: 'YOUR-LICENSE',
  workerUrl: 'https://your-banner.consent.flowconsent.com',
);

// At launch: the screen appears only where the law requires it.
runApp(MaterialApp(
  home: FlowConsentGate(
    onOpenPrivacyPolicy: (url) => launchUrl(Uri.parse(url)),
    child: const HomePage(),
  ),
));

// Before starting any tracker:
if (FlowConsent.decision.value.can('analytics')) { /* ... */ }
```

- `FlowConsent.decision` is a `ValueListenable`: rebuild or start SDKs on change.
- `FlowConsent.withdrawConsent()` records a refusal, as easily as a consent.
- `FlowConsent.googleConsentMap()` feeds Firebase `setConsent`.
- `FlowConsent.webViewBootstrapScript()` keeps the web banner quiet in a WebView.
- iOS: request App Tracking Transparency only if `shouldRequestATT()` is true,
  and call `applyATTDenial()` when it is denied.
- `fetchRemoteConfig(debugCountry: 'DE')` tests another country. Never ship it.

For your own design, use `ConsentScreenContent` (texts, categories, legal link)
and call `setConsent`.

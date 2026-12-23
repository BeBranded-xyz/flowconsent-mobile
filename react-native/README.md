# @flowconsent/react-native

FlowConsent for React Native 0.76+ (new architecture): consent decision, proof
of consent and a ready-made consent screen, on top of the native SDKs. Works in
Expo with a development build (not in Expo Go).

```sh
npm install @flowconsent/react-native && npx pod-install
```

```tsx
import { can, FlowConsent, FlowConsentGate, useConsent } from '@flowconsent/react-native'

// Once, before rendering:
const ready = FlowConsent.configure({
  licenseCode: 'YOUR-LICENSE',
  workerUrl: 'https://your-banner.consent.flowconsent.com',
})

function App() {
  const consent = useConsent()
  const analytics = can(consent, 'analytics') // denied by default
  return (
    <>
      <Home analytics={analytics} />
      {/* Appears only where the law requires it. */}
      <FlowConsentGate />
    </>
  )
}
```

- `FlowConsent.withdrawConsent()` records a refusal, as easily as a consent.
- `FlowConsent.googleConsentMap()` feeds Firebase `setConsent`.
- `FlowConsent.webViewBootstrapScript()` goes to `injectedJavaScriptBeforeContentLoaded`.
- iOS: request App Tracking Transparency only if `shouldRequestATT()` is true,
  and call `applyATTDenial()` when it is denied.
- `<FlowConsentGate debugCountry="DE" />` tests another country. Never ship it.

For your own design, use the texts and categories of
`(await FlowConsent.fetchRemoteConfig()).screen` and call `setConsent`.

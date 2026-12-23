import type { ConsentDecision, ConsentScreenContent, RemoteConfig } from './types'

/** The native module, seen from JavaScript. */
export interface NativeModule {
  configure(licenseCode: string, workerUrl: string): Promise<void>
  fetchRemoteConfig(debugCountry: string | null): Promise<object>
  readConsent(): Promise<object>
  setConsent(analytics: boolean, marketing: boolean, preferences: boolean, services: object): Promise<object>
  withdrawConsent(): Promise<object>
  clearConsent(): Promise<object>
  shouldShowConsentScreen(): Promise<boolean>
  googleConsentMap(): Promise<object>
  webViewBootstrapScript(): Promise<string | null>
  screenContent(): Promise<object>
  shouldRequestATT(): Promise<boolean>
  applyATTDenial(): Promise<object>
}

/** Everything is denied until a valid choice is read. */
export const DENIED: ConsentDecision = {
  allowed: { functional: true, analytics: false, marketing: false, preferences: false },
  services: {},
  reason: 'no_cookie',
  hasValidConsent: false,
  decidedAtMs: null,
  visitorId: null,
  configHash: null,
}

/** `can(decision, 'analytics')` or `can(decision, 'google-analytics')`. Denied by default. */
export function can(decision: ConsentDecision, categoryOrServiceId: string): boolean {
  const { allowed, services } = decision
  const own = (map: object) => Object.prototype.hasOwnProperty.call(map, categoryOrServiceId)
  if (own(allowed)) return allowed[categoryOrServiceId] === true
  return own(services) && services[categoryOrServiceId] === true
}

export function createClient(native: NativeModule) {
  let current = DENIED
  const listeners = new Set<() => void>()
  const update = async (result: Promise<object>): Promise<ConsentDecision> => {
    current = (await result) as ConsentDecision
    listeners.forEach((listener) => listener())
    return current
  }
  return {
    /** License code and Worker URL of your banner (FlowConsent app, Publish). */
    async configure(options: { licenseCode: string; workerUrl: string }): Promise<ConsentDecision> {
      await native.configure(options.licenseCode, options.workerUrl)
      return update(native.readConsent())
    },
    /** Rejects when the server cannot be reached. `debugCountry` ("DE", "US-CA") is for QA only. */
    async fetchRemoteConfig(options: { debugCountry?: string } = {}): Promise<RemoteConfig> {
      const config = (await native.fetchRemoteConfig(options.debugCountry ?? null)) as RemoteConfig
      // The configuration may have changed since the choice was made.
      await update(native.readConsent())
      return config
    },
    readConsent: () => update(native.readConsent()),
    /** Saves the choice and sends the proof (best effort, never blocking). */
    setConsent: (choice: { analytics: boolean; marketing: boolean; preferences?: boolean; services?: Record<string, boolean> }) =>
      update(native.setConsent(choice.analytics, choice.marketing, choice.preferences ?? false, choice.services ?? {})),
    /** Records a refusal and sends it as proof (GDPR art. 7(3)). */
    withdrawConsent: () => update(native.withdrawConsent()),
    clearConsent: () => update(native.clearConsent()),
    /** True without a valid choice, except where the law requires no banner. */
    shouldShowConsentScreen: () => native.shouldShowConsentScreen(),
    /** Map for Firebase `setConsent` (Consent Mode v2). */
    googleConsentMap: () => native.googleConsentMap() as Promise<Record<string, 'granted' | 'denied'>>,
    /** `injectedJavaScriptBeforeContentLoaded` of a WebView; null without a stored choice. */
    webViewBootstrapScript: () => native.webViewBootstrapScript(),
    /** Built-in texts, for when the remote configuration cannot be loaded. */
    screenContent: () => native.screenContent() as Promise<ConsentScreenContent>,
    /** iOS: ask for App Tracking Transparency only when this is true. */
    shouldRequestATT: () => native.shouldRequestATT(),
    /** iOS: call it when the visitor denies the ATT prompt. */
    applyATTDenial: () => update(native.applyATTDenial()),
    /** Last known decision, without waiting. */
    getDecision: () => current,
    /** Called on every change; returns the function that removes it. */
    addChangeListener(listener: () => void): () => void {
      listeners.add(listener)
      return () => void listeners.delete(listener)
    },
  }
}

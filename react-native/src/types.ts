export interface ConsentDecision {
  /** By category: functional, analytics, marketing, preferences. */
  allowed: Record<string, boolean>
  services: Record<string, boolean>
  reason: 'ok' | 'no_cookie' | 'malformed' | 'legacy_format' | 'expired' | 'version_mismatch' | 'gpc'
  hasValidConsent: boolean
  decidedAtMs: number | null
  visitorId: string | null
  configHash: string | null
}

export interface ConsentScreenContent {
  language: string
  title: string
  description: string
  acceptAll: string
  rejectAll: string
  customize: string
  save: string
  privacyPolicy: string
  necessary: string
  categories: Array<{ id: 'analytics' | 'marketing' | 'preferences'; label: string }>
  privacyPolicyUrl: string | null
  companyName: string | null
}

export interface RemoteConfig {
  configHash: string | null
  consentModel: string | null
  jurisdiction: {
    code: string | null
    country: string | null
    consentModel: string | null
    regulation: string | null
    bannerRequired: boolean
    maxConsentDays: number | null
    isDebug: boolean
  } | null
  screen: ConsentScreenContent
}

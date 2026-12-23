import type { TurboModule } from 'react-native'
import { TurboModuleRegistry } from 'react-native'

// Codegen reads this file: plain types only. `Object` values are described in
// types.ts.
export interface Spec extends TurboModule {
  configure(licenseCode: string, workerUrl: string): Promise<void>
  fetchRemoteConfig(debugCountry: string | null): Promise<Object>
  readConsent(): Promise<Object>
  setConsent(analytics: boolean, marketing: boolean, preferences: boolean, services: Object): Promise<Object>
  withdrawConsent(): Promise<Object>
  clearConsent(): Promise<Object>
  shouldShowConsentScreen(): Promise<boolean>
  googleConsentMap(): Promise<Object>
  webViewBootstrapScript(): Promise<string | null>
  screenContent(): Promise<Object>
  shouldRequestATT(): Promise<boolean>
  applyATTDenial(): Promise<Object>
}

export default TurboModuleRegistry.getEnforcing<Spec>('FlowConsent')

import { useSyncExternalStore } from 'react'
import { FlowConsent } from './instance'
import type { ConsentDecision } from './types'

/** Current decision; the component renders again on every change. */
export function useConsent(): ConsentDecision {
  return useSyncExternalStore(FlowConsent.addChangeListener, FlowConsent.getDecision)
}

export { FlowConsent }
export { can } from './client'
export { FlowConsentGate, FlowConsentScreen } from './screen'
export type * from './types'

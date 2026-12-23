import NativeFlowConsent from './NativeFlowConsent'
import { createClient, type NativeModule } from './client'

export const FlowConsent = createClient(NativeFlowConsent as NativeModule)

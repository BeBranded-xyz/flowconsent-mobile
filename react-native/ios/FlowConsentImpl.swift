import Foundation

/// Swift side of the TurboModule: Objective-C++ cannot see Swift structs, so
/// everything goes through one method and plain values.
@objc public final class FlowConsentImpl: NSObject {
    private var configured = false

    @objc(run:args:resolve:reject:)
    public func run(
        _ method: String,
        args: [String: Any],
        resolve: @escaping (Any?) -> Void,
        reject: @escaping (String, String) -> Void
    ) {
        if method == "configure" {
            FlowConsent.configure(
                licenseCode: args["licenseCode"] as? String ?? "",
                workerUrl: args["workerUrl"] as? String ?? ""
            )
            configured = true
            return resolve(nil)
        }
        guard configured else { return reject("not_configured", "Call FlowConsent.configure() first.") }
        switch method {
        case "fetchRemoteConfig":
            let country = args["debugCountry"] as? String
            Task {
                do {
                    resolve(FlowConsentBridge.map(try await FlowConsent.fetchRemoteConfig(debugCountry: country)))
                } catch {
                    reject("config_unavailable", error.localizedDescription)
                }
            }
        case "readConsent":
            resolve(FlowConsentBridge.map(FlowConsent.readConsent()))
        case "setConsent":
            resolve(FlowConsentBridge.map(FlowConsent.setConsent(
                analytics: args["analytics"] as? Bool ?? false,
                marketing: args["marketing"] as? Bool ?? false,
                preferences: args["preferences"] as? Bool ?? false,
                services: args["services"] as? [String: Bool] ?? [:]
            )))
        case "withdrawConsent":
            resolve(FlowConsentBridge.map(FlowConsent.withdrawConsent()))
        case "clearConsent":
            FlowConsent.clearConsent()
            resolve(FlowConsentBridge.map(FlowConsent.readConsent()))
        case "shouldShowConsentScreen":
            resolve(FlowConsent.shouldShowConsentScreen())
        case "googleConsentMap":
            resolve(FlowConsent.googleConsentMap())
        case "webViewBootstrapScript":
            resolve(FlowConsent.webViewBootstrapScript())
        case "screenContent":
            resolve(FlowConsentBridge.screen([:]))
        case "shouldRequestATT":
            resolve(FlowConsent.shouldRequestATT())
        case "applyATTDenial":
            resolve(FlowConsentBridge.map(FlowConsent.applyATTDenial()))
        default:
            reject("unknown_method", method)
        }
    }
}

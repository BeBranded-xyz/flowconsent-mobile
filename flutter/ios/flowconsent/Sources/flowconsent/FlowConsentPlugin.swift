import Flutter
import UIKit

public class FlowConsentPlugin: NSObject, FlutterPlugin {
    private var configured = false

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "com.flowconsent/sdk", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(FlowConsentPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        if call.method == "configure" {
            guard let license = args["licenseCode"] as? String, let url = args["workerUrl"] as? String else {
                return result(FlutterError(code: "invalid_arguments", message: "licenseCode and workerUrl are required", details: nil))
            }
            FlowConsent.configure(licenseCode: license, workerUrl: url)
            configured = true
            return result(nil)
        }
        guard configured else {
            return result(FlutterError(code: "not_configured", message: "Call FlowConsent.configure() first.", details: nil))
        }
        switch call.method {
        case "fetchRemoteConfig":
            let country = args["debugCountry"] as? String
            Task { @MainActor in
                do {
                    result(FlowConsentBridge.map(try await FlowConsent.fetchRemoteConfig(debugCountry: country)))
                } catch {
                    result(FlutterError(code: "config_unavailable", message: error.localizedDescription, details: nil))
                }
            }
        case "readConsent":
            result(FlowConsentBridge.map(FlowConsent.readConsent()))
        case "setConsent":
            result(FlowConsentBridge.map(FlowConsent.setConsent(
                analytics: args["analytics"] as? Bool ?? false,
                marketing: args["marketing"] as? Bool ?? false,
                preferences: args["preferences"] as? Bool ?? false,
                services: args["services"] as? [String: Bool] ?? [:]
            )))
        case "withdrawConsent":
            result(FlowConsentBridge.map(FlowConsent.withdrawConsent()))
        case "clearConsent":
            FlowConsent.clearConsent()
            result(FlowConsentBridge.map(FlowConsent.readConsent()))
        case "shouldShowConsentScreen":
            result(FlowConsent.shouldShowConsentScreen())
        case "googleConsentMap":
            result(FlowConsent.googleConsentMap())
        case "webViewBootstrapScript":
            result(FlowConsent.webViewBootstrapScript())
        case "screenContent":
            result(FlowConsentBridge.screen([:]))
        case "shouldRequestATT":
            result(FlowConsent.shouldRequestATT())
        case "applyATTDenial":
            result(FlowConsentBridge.map(FlowConsent.applyATTDenial()))
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}

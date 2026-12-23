import Foundation

/// Plain values for the bridge (Dart / JavaScript). Same keys as the Android side.
enum FlowConsentBridge {
    static func map(_ d: ConsentDecision) -> [String: Any] {
        [
            "allowed": d.allowed,
            "services": d.services,
            "reason": d.reason.rawValue,
            "hasValidConsent": d.hasValidConsent,
            "decidedAtMs": d.decidedAtMs.map { NSNumber(value: $0) } ?? NSNull(),
            "visitorId": d.visitorId ?? NSNull(),
            "configHash": d.configHash ?? NSNull(),
        ]
    }

    static func map(_ c: RemoteConfig) -> [String: Any] {
        [
            "configHash": c.configHash ?? NSNull(),
            "consentModel": c.consentModel ?? NSNull(),
            "jurisdiction": c.jurisdiction.map(map) ?? NSNull(),
            "screen": screen(c.raw),
        ]
    }

    static func map(_ j: Jurisdiction) -> [String: Any] {
        [
            "code": j.code ?? NSNull(),
            "country": j.country ?? NSNull(),
            "consentModel": j.consentModel ?? NSNull(),
            "regulation": j.regulation ?? NSNull(),
            "bannerRequired": j.bannerRequired,
            "maxConsentDays": j.maxConsentDays ?? NSNull(),
            "isDebug": j.isDebug,
        ]
    }

    /// Texts, categories and legal link of the ready-made screen.
    static func screen(_ config: [String: Any]) -> [String: Any] {
        let content = ConsentScreenContent(config: config)
        let t = content.texts
        return [
            "language": t.language,
            "title": t.title,
            "description": t.description,
            "acceptAll": t.acceptAll,
            "rejectAll": t.rejectAll,
            "customize": t.customize,
            "save": t.save,
            "privacyPolicy": t.privacyPolicy,
            "necessary": t.necessary,
            "categories": content.categories.map { ["id": $0.rawValue, "label": t.categories[$0] ?? $0.rawValue] },
            "privacyPolicyUrl": content.privacyPolicyURL?.absoluteString ?? NSNull(),
            "companyName": content.companyName ?? NSNull(),
        ]
    }
}

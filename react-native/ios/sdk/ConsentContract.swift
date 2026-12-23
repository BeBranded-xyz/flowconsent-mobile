// Copied from Sources/FlowConsentCore/ConsentContract.swift by scripts/sync-wrappers.sh. Do not edit.
/// Moteur du contrat de consentement FlowConsent v1 — port Swift, à parité
/// stricte avec le server-sdk (Node) et :core (Kotlin) : les trois passent le
/// même jeu de fixtures (Tests/…/Resources/v1.json). Refus par défaut.
import Foundation

public enum ConsentReason: String {
    case ok, malformed, expired, gpc
    case noCookie = "no_cookie"
    case legacyFormat = "legacy_format"
    case versionMismatch = "version_mismatch"
}

public struct ConsentDecision {
    public let allowed: [String: Bool]
    public let services: [String: Bool]
    public let reason: ConsentReason
    public let hasValidConsent: Bool
    public let decidedAtMs: Int64?
    public let visitorId: String?
    public let configHash: String?

    /// decision.can("analytics") ou decision.can("google-analytics"). Refus par défaut.
    public func can(_ categoryOrServiceId: String) -> Bool {
        allowed[categoryOrServiceId] ?? (services[categoryOrServiceId] == true)
    }
}

public struct ReadConsentOptions {
    public var maxAgeDays: Int
    public var gpc: Bool
    public var expectedConfigHash: String?
    public var nowMs: () -> Int64

    public init(
        maxAgeDays: Int = 395,
        gpc: Bool = false,
        expectedConfigHash: String? = nil,
        nowMs: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.maxAgeDays = maxAgeDays
        self.gpc = gpc
        self.expectedConfigHash = expectedConfigHash
        self.nowMs = nowMs
    }
}

public enum ConsentContract {
    public static let storageKey = "flowconsent_consent"
    private static let cookieName = "cookie_consent"
    private static let denied: [String: Bool] = [
        "functional": true, "analytics": false, "marketing": false, "preferences": false,
    ]

    public static func parse(_ rawValue: String?, options: ReadConsentOptions = ReadConsentOptions()) -> ConsentDecision {
        guard let raw = rawValue, let value = extractValue(raw) else {
            return deniedDecision(options.gpc ? .gpc : .noCookie)
        }

        guard let data = tryDecode(value).data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data),
              let json = parsed as? [String: Any] else {
            return deniedDecision(.malformed)
        }

        guard let prefs = json["preferences"] as? [String: Any] else {
            return deniedDecision(.malformed)
        }

        // Le contrat v1 exige configHash : c'est lui qui invalide le choix
        // quand la configuration change.
        guard let configHash = json["configHash"] as? String, !configHash.isEmpty else {
            return deniedDecision(.legacyFormat)
        }

        let visitorId = json["userId"] as? String
        let timestamp = (json["timestamp"] as? NSNumber).map { Int64(truncating: $0) }

        func deniedWithMeta(_ reason: ConsentReason) -> ConsentDecision {
            ConsentDecision(
                allowed: denied, services: [:], reason: reason,
                hasValidConsent: false, decidedAtMs: timestamp,
                visitorId: visitorId, configHash: configHash
            )
        }

        if let expected = options.expectedConfigHash, configHash != expected {
            return deniedWithMeta(.versionMismatch)
        }
        guard let ts = timestamp else {
            // Pas d'horodatage : impossible de prouver la fraîcheur du choix.
            return deniedWithMeta(.legacyFormat)
        }
        let ageMs = options.nowMs() - ts
        if ageMs > Int64(options.maxAgeDays) * 86_400_000 || ageMs < 0 {
            return deniedWithMeta(.expired)
        }

        // Comparaisons strictes (`=== true` du server-sdk) : une valeur non
        // booléenne ne vaut jamais accord.
        func strictBool(_ key: String) -> Bool { (prefs[key] as? Bool) == true }
        var allowed: [String: Bool] = [
            "functional": (prefs["functional"] as? Bool) != false,
            "analytics": strictBool("analytics"),
            "marketing": strictBool("marketing"),
            "preferences": strictBool("preferences"),
        ]

        var services: [String: Bool] = [:]
        if let svc = prefs["services"] as? [String: Any] {
            for (id, enabled) in svc { services[id] = (enabled as? Bool) == true }
        }

        if options.gpc, allowed["analytics"] == true || allowed["marketing"] == true {
            allowed["analytics"] = false
            allowed["marketing"] = false
            for key in services.keys { services[key] = false }
            return ConsentDecision(
                allowed: allowed, services: services, reason: .gpc,
                hasValidConsent: true, decidedAtMs: ts,
                visitorId: visitorId, configHash: configHash
            )
        }

        return ConsentDecision(
            allowed: allowed, services: services, reason: .ok,
            hasValidConsent: true, decidedAtMs: ts,
            visitorId: visitorId, configHash: configHash
        )
    }

    /// Décision -> états Google Consent Mode v2 (même mapping que la bannière
    /// web et :core Kotlin). À passer à Analytics.setConsent si l'app utilise
    /// Firebase — aucune dépendance ici, ce ne sont que des chaînes.
    public static func toGoogleConsentMap(_ decision: ConsentDecision) -> [String: String] {
        let analytics = decision.allowed["analytics"] == true
        let marketing = decision.allowed["marketing"] == true
        func grant(_ allowed: Bool) -> String { allowed ? "granted" : "denied" }
        return [
            "analytics_storage": grant(analytics),
            "ad_storage": grant(marketing),
            "ad_user_data": grant(marketing),
            "ad_personalization": grant(marketing),
        ]
    }

    /// Doctrine ATT (figée en phase 0) : le prompt ATT ne se justifie que si
    /// le marketing a été accepté via l'écran RGPD. Le SDK ne déclenche JAMAIS
    /// le prompt lui-même — l'app appelle ATTrackingManager quand ceci rend true.
    public static func shouldRequestATT(_ decision: ConsentDecision) -> Bool {
        decision.hasValidConsent && decision.allowed["marketing"] == true
    }

    private static func deniedDecision(_ reason: ConsentReason) -> ConsentDecision {
        ConsentDecision(
            allowed: denied, services: [:], reason: reason,
            hasValidConsent: reason == .ok || reason == .gpc,
            decidedAtMs: nil, visitorId: nil, configHash: nil
        )
    }

    private static func extractValue(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.contains("\(cookieName)=") {
            for part in trimmed.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) })
            where part.hasPrefix("\(cookieName)=") {
                return String(part.dropFirst(cookieName.count + 1))
            }
            return nil
        }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("%7B") || trimmed.hasPrefix("%7b") {
            return trimmed
        }
        return nil
    }

    /// Équivalent decodeURIComponent : removingPercentEncoding laisse le « + »
    /// littéral intact, comme le web.
    private static func tryDecode(_ value: String) -> String {
        value.removingPercentEncoding ?? value
    }
}

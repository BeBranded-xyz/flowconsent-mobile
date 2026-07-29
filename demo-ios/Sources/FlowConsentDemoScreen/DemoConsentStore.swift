/// Glue de démo autour de FlowConsentCore : stockage UserDefaults du contrat
/// v1, config distante (GET /config) et preuve de consentement (POST /track,
/// même payload que la bannière web et la façade Android).
///
/// La façade iOS `FlowConsent` (en développement sur une autre branche)
/// remplacera ce fichier ; la démo code volontairement contre FlowConsentCore
/// seul pour ne pas en dépendre. L'écran (ConsentDemoScreen) ne connaît que
/// ce store — le jour où la façade existe, seul ce fichier change.
import Foundation
import FlowConsentCore

@MainActor
final class DemoConsentStore: ObservableObject {
    @Published private(set) var decision: ConsentDecision
    @Published private(set) var remoteConfigHash: String?
    @Published private(set) var configError: String?
    @Published private(set) var lastProof: String?

    let licenseCode: String
    let workerUrl: URL

    private let defaults = UserDefaults.standard
    private static let visitorKey = "flowconsent_visitor_id"

    init(licenseCode: String, workerUrl: URL) {
        self.licenseCode = licenseCode
        self.workerUrl = workerUrl
        decision = ConsentContract.parse(UserDefaults.standard.string(forKey: ConsentContract.storageKey))
    }

    /// Ré-évalue la décision locale ; avec le config_hash distant si connu,
    /// pour que le changement de config rende `version_mismatch` (critère 4).
    func refresh() {
        var options = ReadConsentOptions()
        options.expectedConfigHash = remoteConfigHash
        decision = ConsentContract.parse(defaults.string(forKey: ConsentContract.storageKey), options: options)
    }

    /// GET /config du Worker routeur : config_hash (re-consentement), textes.
    /// Best-effort : une licence de démo échoue proprement.
    func fetchRemoteConfig() async {
        do {
            let (data, _) = try await URLSession.shared.data(from: workerUrl.appendingPathComponent("config"))
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            if let hash = json?["config_hash"] as? String, !hash.isEmpty {
                remoteConfigHash = hash
            }
        } catch {
            configError = error.localizedDescription
        }
        refresh()
    }

    /// Stocke le choix au format du contrat v1 puis envoie la preuve à
    /// POST /track (asynchrone, best-effort : la preuve ne bloque jamais l'UI).
    func setConsent(analytics: Bool, marketing: Bool, preferences: Bool) {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let record: [String: Any] = [
            "accepted": true,
            "preferences": [
                "functional": true,
                "analytics": analytics,
                "marketing": marketing,
                "preferences": preferences,
                "services": [String: Bool](),
            ],
            "userId": visitorId(),
            "configHash": remoteConfigHash ?? "unfetched",
            "timestamp": timestamp,
            "bannerVersion": "mobile-sdk-demo/0.1.0",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: record),
           let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: ConsentContract.storageKey)
        }
        let action = (analytics || marketing || preferences) ? "accept" : "reject"
        track(action: action, record: record, timestamp: timestamp)
        refresh()
    }

    func clear() {
        defaults.removeObject(forKey: ConsentContract.storageKey)
        lastProof = nil
        refresh()
    }

    /// Doctrine ATT (§5 du cadrage) : un refus ATT force `marketing: false`
    /// dans le contrat local — l'inverse n'est pas vrai.
    func forceMarketingOff() {
        guard decision.allowed["marketing"] == true else { return }
        setConsent(
            analytics: decision.allowed["analytics"] == true,
            marketing: false,
            preferences: decision.allowed["preferences"] == true
        )
    }

    /// Pseudonyme stable local (jamais l'IDFA), même rôle que le userId web.
    private func visitorId() -> String {
        if let existing = defaults.string(forKey: Self.visitorKey) { return existing }
        let id = "user_" + UUID().uuidString
        defaults.set(id, forKey: Self.visitorKey)
        return id
    }

    /// Même payload que la bannière web et la façade Android : les
    /// consentements mobiles arrivent dans le Consent Registry, les stats et
    /// les webhooks sans changement serveur.
    private func track(action: String, record: [String: Any], timestamp: Int64) {
        let payload: [String: Any] = [
            "userId": visitorId(),
            "bannerId": licenseCode,
            "action": action,
            "consent": record,
            "preferences": record["preferences"] ?? [:],
            "configHash": record["configHash"] ?? "unfetched",
            "timestamp": timestamp,
            "collectionMethod": "mobile-sdk",
            "platform": "ios",
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var request = URLRequest(url: workerUrl.appendingPathComponent("track"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let summary = "POST \(workerUrl.absoluteString)/track (action: \(action), collectionMethod: mobile-sdk, platform: ios)"
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
        lastProof = summary
    }
}

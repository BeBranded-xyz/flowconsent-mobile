// Copied from Sources/FlowConsent/FlowConsent.swift by scripts/sync-wrappers.sh. Do not edit.
/// Façade iOS de FlowConsent : stockage local du contrat v1 (UserDefaults),
/// config distante (re-consentement par config_hash) et preuve de consentement
/// via le POST /track du Worker — le même que la bannière web, donc Consent
/// Registry, stats et webhooks fonctionnent sans code serveur ajouté.
///
/// Miroir strict de la façade Android (`:android`). Le SDK décide et prouve ;
/// il n'impose pas d'UI. L'app affiche son propre écran et appelle setConsent().
import Foundation

/// Juridiction du visiteur, résolue par le serveur (même source que la
/// bannière web). `nil` dans RemoteConfig si le Worker est antérieur à v0.2.
public struct Jurisdiction: Equatable {
    public let code: String?
    public let country: String?
    /// "opt-in" (choix requis avant tout traceur) ou "opt-out" (US, etc.).
    public let consentModel: String?
    public let regulation: String?
    public let bannerRequired: Bool
    public let rejectOneClick: Bool
    public let gpcRequired: Bool
    public let maxConsentDays: Int?
    /// Pays inconnu : règle la plus stricte appliquée.
    public let isFallback: Bool
    /// Réponse forcée par `debugCountry` : jamais en production.
    public let isDebug: Bool

    init?(json: [String: Any]?) {
        guard let json else { return nil }
        code = json["code"] as? String
        country = json["country"] as? String
        consentModel = json["consent_model"] as? String
        regulation = json["regulation"] as? String
        bannerRequired = (json["banner_required"] as? Bool) ?? true
        rejectOneClick = (json["reject_one_click"] as? Bool) ?? false
        gpcRequired = (json["gpc_required"] as? Bool) ?? false
        maxConsentDays = (json["max_consent_days"] as? NSNumber)?.intValue
        isFallback = (json["is_fallback"] as? Bool) ?? false
        isDebug = (json["debug"] as? Bool) ?? false
    }
}

public struct RemoteConfig {
    public let configHash: String?
    public let consentModel: String?
    public let jurisdiction: Jurisdiction?
    public let raw: [String: Any]
}

public enum FlowConsent {
    public static let sdkVersion = "0.3.0"

    /// Pseudonyme visiteur, même rôle que `visitor_id` dans les
    /// SharedPreferences « flowconsent » côté Android — préfixé ici car
    /// UserDefaults.standard est un espace de noms global.
    static let visitorIdKey = "flowconsent_visitor_id"

    private static let lock = NSLock()
    private static var licenseCode = ""
    private static var workerUrl = ""
    private static var defaults: UserDefaults = .standard
    private static var session: URLSession = .shared
    private static var remoteConfigHash: String?
    private static var jurisdiction: Jurisdiction?
    private static var listeners: [UUID: (ConsentDecision) -> Void] = [:]

    /// Dernière preuve /track en vol (best-effort, jamais bloquante).
    /// Interne : les tests l'attendent pour inspecter la requête stubée.
    static var lastTrackTask: Task<Void, Never>?

    /// `userDefaults` et `session` ne servent qu'aux tests (stub URLProtocol) ;
    /// une app n'a besoin que de `licenseCode` et `workerUrl`, comme Android.
    public static func configure(
        licenseCode: String,
        workerUrl: String,
        userDefaults: UserDefaults = .standard,
        session: URLSession = .shared
    ) {
        lock.lock()
        defer { lock.unlock() }
        self.licenseCode = licenseCode
        self.workerUrl = trimTrailingSlashes(workerUrl)
        self.defaults = userDefaults
        self.session = session
        // Contrairement à Android (singleton de process jamais reconfiguré),
        // on repart d'un hash inconnu : une reconfiguration change de bannière.
        self.remoteConfigHash = nil
        self.jurisdiction = nil
    }

    /// Décision locale. Passe le config_hash distant s'il a été récupéré.
    public static func readConsent(options: ReadConsentOptions = ReadConsentOptions()) -> ConsentDecision {
        lock.lock()
        let stored = defaults.string(forKey: ConsentContract.storageKey)
        let remoteHash = remoteConfigHash
        let maxDays = jurisdiction?.maxConsentDays
        lock.unlock()
        var opts = options
        if opts.expectedConfigHash == nil, let remoteHash {
            opts.expectedConfigHash = remoteHash
        }
        // Plafond du pays (ex. 6 mois) s'il est plus court que celui demandé.
        if let maxDays, maxDays > 0, maxDays < opts.maxAgeDays {
            opts.maxAgeDays = maxDays
        }
        return ConsentContract.parse(stored, options: opts)
    }

    /// Enregistre le choix du visiteur, met à jour la décision locale et envoie
    /// la preuve au Worker (asynchrone, best-effort : la preuve ne doit jamais
    /// bloquer l'UI ni faire échouer le choix).
    @discardableResult
    public static func setConsent(
        analytics: Bool,
        marketing: Bool,
        preferences: Bool = false,
        services: [String: Bool] = [:]
    ) -> ConsentDecision {
        lock.lock()
        let record: [String: Any] = [
            "accepted": true,
            "preferences": [
                "functional": true,
                "analytics": analytics,
                "marketing": marketing,
                "preferences": preferences,
                "services": services,
            ] as [String: Any],
            "userId": visitorIdLocked(),
            "configHash": remoteConfigHash ?? "unfetched",
            "timestamp": nowMs(),
            "bannerVersion": "mobile-sdk/\(sdkVersion)",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: record),
           let json = String(data: data, encoding: .utf8) {
            defaults.set(json, forKey: ConsentContract.storageKey)
        }
        lock.unlock()

        let granted = analytics || marketing || preferences || services.values.contains(true)
        track(accepted: granted, record: record)
        return notify(readConsent())
    }

    /// Retrait du consentement : aussi simple que de le donner (RGPD art. 7.3).
    /// Enregistre un refus et l'envoie comme preuve, au lieu d'effacer.
    @discardableResult
    public static func withdrawConsent() -> ConsentDecision {
        setConsent(analytics: false, marketing: false, preferences: false)
    }

    public static func clearConsent() {
        lock.lock()
        defaults.removeObject(forKey: ConsentContract.storageKey)
        lock.unlock()
        _ = notify(readConsent())
    }

    /// L'écran de consentement doit-il s'afficher ? Vrai sans choix valide,
    /// sauf si le serveur dit que le pays du visiteur n'en exige pas.
    /// Sans config distante, on demande (prudence).
    public static func shouldShowConsentScreen() -> Bool {
        if readConsent().hasValidConsent { return false }
        lock.lock()
        let j = jurisdiction
        lock.unlock()
        guard let j else { return true }
        return j.bannerRequired || j.consentModel == "opt-in"
    }

    /// Dernière juridiction reçue de GET /config.
    public static var currentJurisdiction: Jurisdiction? {
        lock.lock()
        defer { lock.unlock() }
        return jurisdiction
    }

    /// Carte pour `Analytics.setConsent` (Firebase, Consent Mode v2).
    public static func googleConsentMap() -> [String: String] {
        ConsentContract.toGoogleConsentMap(readConsent())
    }

    /// Prévenu à chaque changement de décision (choix, retrait, refus ATT).
    /// Garder le jeton ; `removeChangeListener` pour arrêter.
    @discardableResult
    public static func addChangeListener(_ listener: @escaping (ConsentDecision) -> Void) -> UUID {
        let id = UUID()
        lock.lock()
        listeners[id] = listener
        lock.unlock()
        return id
    }

    public static func removeChangeListener(_ id: UUID) {
        lock.lock()
        listeners[id] = nil
        lock.unlock()
    }

    /// Pont WebView : script à injecter au début du document (WKUserScript,
    /// `.atDocumentStart`) pour que la bannière web reconnaisse le choix fait
    /// dans l'app et ne redemande pas. `nil` sans choix enregistré.
    public static func webViewBootstrapScript() -> String? {
        lock.lock()
        let stored = defaults.string(forKey: ConsentContract.storageKey)
        lock.unlock()
        guard let stored,
              let data = try? JSONSerialization.data(withJSONObject: [stored]),
              let array = String(data: data, encoding: .utf8) else { return nil }
        let literal = String(array.dropFirst().dropLast())
        return """
        (function(){try{var v=\(literal);localStorage.setItem('cookie_consent',v);\
        document.cookie='cookie_consent='+encodeURIComponent(v)+'; path=/; max-age=34128000; SameSite=Lax'\
        +(location.protocol==='https:'?'; Secure':'');}catch(e){}})();
        """
    }

    /// GET /config : config_hash (re-consentement), modèle, textes.
    /// `debugCountry` (ex. "DE", "US-CA") : géographie de test pour la QA,
    /// comme ConsentDebugSettings de Google UMP. Ne jamais le livrer en prod.
    public static func fetchRemoteConfig(debugCountry: String? = nil) async throws -> RemoteConfig {
        let (base, session) = transport()
        var components = URLComponents(string: "\(base)/config")
        if let debugCountry {
            components?.queryItems = [URLQueryItem(name: "debug_country", value: debugCountry.uppercased())]
        }
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let (data, response) = try await session.fcData(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        let hash = nonEmpty(json["config_hash"] as? String)
        let place = Jurisdiction(json: json["jurisdiction"] as? [String: Any])
        setRemote(hash: hash, jurisdiction: place)
        return RemoteConfig(
            configHash: hash,
            consentModel: nonEmpty(json["consent_model"] as? String),
            jurisdiction: place,
            raw: json
        )
    }

    /// Doctrine ATT (figée en phase 0, règle dans FlowConsentCore) : le prompt
    /// ATT ne se justifie que si `marketing` a été accepté via l'écran RGPD.
    /// Le SDK ne déclenche JAMAIS le prompt — l'app appelle ATTrackingManager
    /// quand ceci rend true.
    public static func shouldRequestATT() -> Bool {
        ConsentContract.shouldRequestATT(readConsent())
    }

    /// Refus ATT ⇒ forcer `marketing: false` dans l'enregistrement local
    /// (l'inverse n'est pas vrai : un accord ATT n'accorde rien côté RGPD).
    /// Pas de nouvelle preuve /track : c'est une restriction OS appliquée au
    /// choix existant, pas un nouveau choix du visiteur.
    @discardableResult
    public static func applyATTDenial() -> ConsentDecision {
        lock.lock()
        if let stored = defaults.string(forKey: ConsentContract.storageKey),
           let data = stored.data(using: .utf8),
           var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           var prefs = json["preferences"] as? [String: Any] {
            prefs["marketing"] = false
            json["preferences"] = prefs
            if let out = try? JSONSerialization.data(withJSONObject: json),
               let text = String(data: out, encoding: .utf8) {
                defaults.set(text, forKey: ConsentContract.storageKey)
            }
        }
        lock.unlock()
        return notify(readConsent())
    }

    // MARK: - Interne

    private static func notify(_ decision: ConsentDecision) -> ConsentDecision {
        lock.lock()
        let current = Array(listeners.values)
        lock.unlock()
        for listener in current { listener(decision) }
        return decision
    }

    /// Verrouillage dans des aides synchrones : NSLock ne doit pas traverser
    /// un point de suspension (erreur en mode Swift 6).
    private static func transport() -> (base: String, session: URLSession) {
        lock.lock()
        defer { lock.unlock() }
        return (workerUrl, session)
    }

    private static func setRemote(hash: String?, jurisdiction place: Jurisdiction?) {
        lock.lock()
        defer { lock.unlock() }
        remoteConfigHash = hash
        jurisdiction = place
    }

    /// Pseudonyme stable local (jamais l'IDFA), même rôle que le userId web.
    private static func visitorIdLocked() -> String {
        if let existing = defaults.string(forKey: visitorIdKey) { return existing }
        let id = "user_" + UUID().uuidString.lowercased()
        defaults.set(id, forKey: visitorIdKey)
        return id
    }

    /// Même payload que la façade Android, champ par champ — seul
    /// `platform` diffère.
    private static func track(accepted: Bool, record: [String: Any]) {
        lock.lock()
        let payload: [String: Any] = [
            "userId": record["userId"] ?? "",
            "bannerId": licenseCode,
            "action": accepted ? "accept" : "reject",
            "consent": record,
            "preferences": record["preferences"] ?? [:],
            "configHash": record["configHash"] ?? "",
            "timestamp": record["timestamp"] ?? 0,
            "collectionMethod": "mobile-sdk",
            "platform": "ios",
        ]
        let url = URL(string: "\(workerUrl)/track")
        let session = self.session
        lock.unlock()
        guard let url, let body = try? JSONSerialization.data(withJSONObject: payload) else { return }

        lastTrackTask = Task {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 8
            request.httpBody = body
            _ = try? await session.fcData(for: request)
        }
    }

    private static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private static func trimTrailingSlashes(_ url: String) -> String {
        var result = url
        while result.hasSuffix("/") { result.removeLast() }
        return result
    }
}

private extension URLSession {
    /// `URLSession.data(for:)` n'existe qu'à partir d'iOS 15 ; le package
    /// supporte iOS 14, d'où ce pont par continuation.
    func fcData(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            let task = dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, let response {
                    continuation.resume(returning: (data, response))
                } else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                }
            }
            task.resume()
        }
    }
}

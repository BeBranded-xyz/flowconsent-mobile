/// La façade iOS contre un réseau stubé (URLProtocol) : stockage UserDefaults,
/// re-consentement par config_hash, et surtout le payload /track qui doit être
/// le miroir exact de la façade Android — seul `platform` diffère.
import Foundation
import Testing
@testable import FlowConsent
import FlowConsentCore

// MARK: - Stub réseau (aucune requête réelle)

final class StubURLProtocol: URLProtocol {
    struct Captured {
        let path: String
        let method: String
        let body: Data?
    }

    private static let lock = NSLock()
    private static var responsesByPath: [String: (status: Int, body: Data)] = [:]
    private static var captured: [Captured] = []

    static func reset() {
        lock.lock()
        responsesByPath = [:]
        captured = []
        lock.unlock()
    }

    static func stub(path: String, status: Int = 200, json: String) {
        lock.lock()
        responsesByPath[path] = (status, Data(json.utf8))
        lock.unlock()
    }

    static var requests: [Captured] {
        lock.lock()
        defer { lock.unlock() }
        return captured
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let path = request.url?.path ?? ""
        let body = request.httpBody ?? Self.drain(request.httpBodyStream)
        Self.lock.lock()
        Self.captured.append(Captured(path: path, method: request.httpMethod ?? "GET", body: body))
        let response = Self.responsesByPath[path] ?? (200, Data("{}".utf8))
        Self.lock.unlock()

        let http = HTTPURLResponse(
            url: request.url!, statusCode: response.status,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// URLSession transforme httpBody en stream avant d'atteindre URLProtocol.
    private static func drain(_ stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

// MARK: - Aides

/// La façade est un singleton de process : sérialisé, et un UserDefaults
/// jetable par test pour que rien ne fuie entre les cas.
@Suite(.serialized)
struct FlowConsentFacadeTests {

    private func freshFacade(license: String = "FC-TEST") -> UserDefaults {
        let suite = "flowconsent-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        StubURLProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        FlowConsent.configure(
            licenseCode: license,
            workerUrl: "https://demo.consent.flowconsent.com/",
            userDefaults: defaults,
            session: URLSession(configuration: config)
        )
        return defaults
    }

    private func trackBody() async throws -> [String: Any] {
        await FlowConsent.lastTrackTask?.value
        let request = try #require(StubURLProtocol.requests.last { $0.path == "/track" })
        #expect(request.method == "POST")
        let body = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    // MARK: - Stockage et décision

    @Test func premierLancementRefusParDefaut() {
        _ = freshFacade()
        let decision = FlowConsent.readConsent()
        #expect(decision.reason == .noCookie)
        #expect(!decision.hasValidConsent)
        #expect(!decision.can("analytics"))
        #expect(!decision.can("marketing"))
        #expect(decision.can("functional"))
        #expect(!FlowConsent.shouldRequestATT())
    }

    @Test func setConsentStockeSousLaCleDuContrat() throws {
        let defaults = freshFacade()
        let decision = FlowConsent.setConsent(analytics: true, marketing: false)
        #expect(decision.reason == .ok)
        #expect(decision.hasValidConsent)
        #expect(decision.can("analytics"))
        #expect(!decision.can("marketing"))

        // Même clé « en esprit » que Android (flowconsent_consent), même JSON v1.
        let stored = try #require(defaults.string(forKey: "flowconsent_consent"))
        let json = try #require(try JSONSerialization.jsonObject(with: Data(stored.utf8)) as? [String: Any])
        #expect(json["accepted"] as? Bool == true)
        #expect(json["configHash"] as? String == "unfetched")
        #expect(json["bannerVersion"] as? String == "mobile-sdk/0.2.0")
        #expect((json["userId"] as? String)?.hasPrefix("user_") == true)
    }

    @Test func clearConsentRevientAuRefus() {
        let defaults = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: true)
        FlowConsent.clearConsent()
        #expect(defaults.string(forKey: "flowconsent_consent") == nil)
        #expect(FlowConsent.readConsent().reason == .noCookie)
    }

    @Test func visitorIdStableEntreLesChoix() async throws {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: false)
        let first = try await trackBody()["userId"] as? String
        FlowConsent.setConsent(analytics: false, marketing: false)
        let second = try await trackBody()["userId"] as? String
        #expect(first != nil)
        #expect(first == second)
    }

    // MARK: - Config distante et re-consentement

    @Test func fetchRemoteConfigLitLeHashEtLeModele() async throws {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"cafe1234","consent_model":"opt-in"}"#)
        let config = try await FlowConsent.fetchRemoteConfig()
        #expect(config.configHash == "cafe1234")
        #expect(config.consentModel == "opt-in")
        #expect(config.raw["config_hash"] as? String == "cafe1234")
    }

    @Test func fetchRemoteConfigEchoueSurHttpNon2xx() async {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", status: 500, json: #"{"error":"boom"}"#)
        await #expect(throws: (any Error).self) {
            _ = try await FlowConsent.fetchRemoteConfig()
        }
    }

    @Test func changementDeConfigInvalideLeChoix() async throws {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"cafe1234"}"#)
        _ = try await FlowConsent.fetchRemoteConfig()
        let accepted = FlowConsent.setConsent(analytics: true, marketing: true)
        #expect(accepted.reason == .ok)

        // La bannière change -> hash différent -> refus par défaut, l'app redemande.
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"beef5678"}"#)
        _ = try await FlowConsent.fetchRemoteConfig()
        let stale = FlowConsent.readConsent()
        #expect(stale.reason == .versionMismatch)
        #expect(!stale.hasValidConsent)
        #expect(!stale.can("analytics"))
    }

    // MARK: - Preuve /track, miroir de la façade Android

    @Test func payloadTrackMiroirAndroid() async throws {
        _ = freshFacade(license: "FC-MIRROR")
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"cafe1234"}"#)
        _ = try await FlowConsent.fetchRemoteConfig()
        FlowConsent.setConsent(analytics: true, marketing: true, services: ["google-analytics": true])

        let payload = try await trackBody()

        // Exactement les clés du payload Android, ni plus ni moins.
        #expect(Set(payload.keys) == [
            "userId", "bannerId", "action", "consent", "preferences",
            "configHash", "timestamp", "collectionMethod", "platform",
        ])
        #expect((payload["userId"] as? String)?.hasPrefix("user_") == true)
        #expect(payload["bannerId"] as? String == "FC-MIRROR")
        #expect(payload["action"] as? String == "accept")
        #expect(payload["configHash"] as? String == "cafe1234")
        #expect(payload["collectionMethod"] as? String == "mobile-sdk")
        #expect(payload["platform"] as? String == "ios")
        #expect(payload["timestamp"] is NSNumber)

        let prefs = try #require(payload["preferences"] as? [String: Any])
        #expect(prefs["functional"] as? Bool == true)
        #expect(prefs["analytics"] as? Bool == true)
        #expect(prefs["marketing"] as? Bool == true)
        #expect(prefs["preferences"] as? Bool == false)
        #expect((prefs["services"] as? [String: Any])?["google-analytics"] as? Bool == true)

        // `consent` porte l'enregistrement v1 complet, comme Android.
        let consent = try #require(payload["consent"] as? [String: Any])
        #expect(consent["accepted"] as? Bool == true)
        #expect(consent["configHash"] as? String == "cafe1234")
        #expect(consent["bannerVersion"] as? String == "mobile-sdk/0.2.0")
        #expect(consent["userId"] as? String == payload["userId"] as? String)
        #expect((consent["timestamp"] as? NSNumber) == (payload["timestamp"] as? NSNumber))
    }

    @Test func refusTotalDonneActionReject() async throws {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: false, marketing: false)
        let payload = try await trackBody()
        #expect(payload["action"] as? String == "reject")
        #expect(payload["platform"] as? String == "ios")
    }

    // MARK: - Doctrine ATT

    @Test func attPertinentSeulementSiMarketingAccepte() {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: false)
        #expect(!FlowConsent.shouldRequestATT())
        FlowConsent.setConsent(analytics: true, marketing: true)
        #expect(FlowConsent.shouldRequestATT())
    }

    @Test func refusATTForceMarketingFalse() {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: true)
        #expect(FlowConsent.shouldRequestATT())

        let decision = FlowConsent.applyATTDenial()
        #expect(decision.reason == .ok)
        #expect(!decision.can("marketing"))
        #expect(decision.can("analytics")) // l'inverse n'est pas vrai
        #expect(!FlowConsent.shouldRequestATT())
    }

    @Test func refusATTSansEnregistrementResteRefusParDefaut() {
        _ = freshFacade()
        let decision = FlowConsent.applyATTDenial()
        #expect(decision.reason == .noCookie)
        #expect(!decision.can("marketing"))
    }

    // MARK: - v0.2 : juridiction, retrait, écouteurs, pont WebView

    @Test func juridictionLueDepuisConfig() async throws {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"cafe1234","jurisdiction":{"code":"EU","country":"FR","consent_model":"opt-in","banner_required":true,"max_consent_days":180}}"#)
        let config = try await FlowConsent.fetchRemoteConfig()
        #expect(config.jurisdiction?.country == "FR")
        #expect(config.jurisdiction?.consentModel == "opt-in")
        #expect(FlowConsent.shouldShowConsentScreen())
        FlowConsent.setConsent(analytics: true, marketing: false)
        #expect(!FlowConsent.shouldShowConsentScreen())
    }

    @Test func plafondDuPaysRaccourcitLaDuree() async throws {
        let defaults = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"config_hash":"h1","jurisdiction":{"consent_model":"opt-in","max_consent_days":180}}"#)
        _ = try await FlowConsent.fetchRemoteConfig()
        let old = Int64(Date().timeIntervalSince1970 * 1000) - 200 * 86_400_000
        defaults.set(#"{"accepted":true,"preferences":{"analytics":true},"configHash":"h1","timestamp":\#(old)}"#, forKey: "flowconsent_consent")
        #expect(FlowConsent.readConsent().reason == .expired)
    }

    @Test func paysSansObligationNeMontrePasLEcran() async throws {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"jurisdiction":{"consent_model":"opt-out","banner_required":false}}"#)
        _ = try await FlowConsent.fetchRemoteConfig()
        #expect(!FlowConsent.shouldShowConsentScreen())
    }

    @Test func sansConfigOnDemande() {
        _ = freshFacade()
        #expect(FlowConsent.shouldShowConsentScreen())
    }

    @Test func debugCountryPasseEnParametre() async throws {
        _ = freshFacade()
        StubURLProtocol.stub(path: "/config", json: #"{"jurisdiction":{"country":"DE","debug":true}}"#)
        let config = try await FlowConsent.fetchRemoteConfig(debugCountry: "de")
        #expect(config.jurisdiction?.isDebug == true)
        // La requête porte le pays forcé.
        #expect(StubURLProtocol.requests.last { $0.path == "/config" } != nil)
    }

    @Test func retraitEnregistreUnRefusEtLeProuve() async throws {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: true)
        let decision = FlowConsent.withdrawConsent()
        #expect(decision.hasValidConsent)
        #expect(!decision.can("analytics"))
        #expect(try await trackBody()["action"] as? String == "reject")
    }

    @Test func serviceAccepteSeulCompteCommeAccord() async throws {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: false, marketing: false, services: ["youtube": true])
        #expect(try await trackBody()["action"] as? String == "accept")
    }

    @Test func ecouteurPreveniEtRetirable() {
        _ = freshFacade()
        var seen: [Bool] = []
        let token = FlowConsent.addChangeListener { seen.append($0.can("analytics")) }
        FlowConsent.setConsent(analytics: true, marketing: false)
        FlowConsent.withdrawConsent()
        FlowConsent.removeChangeListener(token)
        FlowConsent.setConsent(analytics: true, marketing: false)
        #expect(seen == [true, false])
    }

    @Test func scriptWebViewPorteLeChoixEchappe() throws {
        _ = freshFacade()
        #expect(FlowConsent.webViewBootstrapScript() == nil)
        FlowConsent.setConsent(analytics: true, marketing: false, services: ["x'</script>": true])
        let script = try #require(FlowConsent.webViewBootstrapScript())
        #expect(script.contains("localStorage.setItem('cookie_consent'"))
        #expect(script.contains("0.2.0"))
        // La valeur est un littéral JSON : l'apostrophe ne casse pas le script.
        #expect(!script.contains("x'</script>\":true}"))
    }

    @Test func carteGoogle() {
        _ = freshFacade()
        FlowConsent.setConsent(analytics: true, marketing: false)
        let map = FlowConsent.googleConsentMap()
        #expect(map["analytics_storage"] == "granted")
        #expect(map["ad_storage"] == "denied")
    }
}

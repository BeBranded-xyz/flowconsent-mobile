/// Écran de consentement : textes, catégories, actions. La logique vit dans
/// ConsentScreenContent (sans SwiftUI) ; ces tests la couvrent entièrement.
import Foundation
import Testing
@testable import FlowConsent
import FlowConsentCore

struct ConsentScreenContentTests {
    let config: [String: Any] = [
        "language": "fr",
        "title": "Vos données chez Acme",
        "description": "Acme mesure son audience.",
        "buttons": ["accept": ["text": "J'accepte"], "reject": ["text": ""], "preferences": ["text": "Choisir"]],
        "translations": [
            "en": ["title": "Your data at Acme", "accept_button": "I agree"],
        ],
        "services": [
            "ga4": ["category": "analytics", "enabled": true],
            "stripe": ["category": "necessary", "enabled": true],
            "meta": ["category": "marketing", "enabled": false],
        ],
        "legal": ["privacy_policy_url": "https://acme.fr/confidentialite", "company_name": "Acme SAS"],
    ]

    @Test func textesDuBuilderDansLaLangueDeLaBanniere() {
        let c = ConsentScreenContent(config: config, preferredLanguages: ["fr-FR"])
        #expect(c.texts.language == "fr")
        #expect(c.texts.title == "Vos données chez Acme")
        #expect(c.texts.acceptAll == "J'accepte")
        // Bouton vide dans le Builder : texte intégré, jamais un bouton muet.
        #expect(c.texts.rejectAll == "Tout refuser")
        #expect(c.texts.customize == "Choisir")
    }

    @Test func traductionPuisTexteIntegrePourLesChampsManquants() {
        let c = ConsentScreenContent(config: config, preferredLanguages: ["en-GB"])
        #expect(c.texts.language == "en")
        #expect(c.texts.title == "Your data at Acme")
        #expect(c.texts.acceptAll == "I agree")
        // Description absente de la traduction : pas le texte français.
        #expect(c.texts.description.hasPrefix("We use trackers"))
    }

    @Test func langueInconnueRetombeSurLaLangueDeLaBanniere() {
        let c = ConsentScreenContent(config: config, preferredLanguages: ["ja-JP"])
        #expect(c.texts.language == "fr")
    }

    @Test func sansConfigTextesIntegresEtTroisCategories() {
        let c = ConsentScreenContent(config: [:], preferredLanguages: ["de-DE"])
        #expect(c.texts.title == "Ihre Privatsphäre")
        #expect(c.categories == [.analytics, .marketing, .preferences])
        #expect(c.privacyPolicyURL == nil)
    }

    @Test func seulesLesCategoriesDesServicesActifs() {
        let c = ConsentScreenContent(config: config, preferredLanguages: ["fr"])
        // meta désactivé, stripe nécessaire : seule la mesure d'audience est demandée.
        #expect(c.categories == [.analytics])
        #expect(c.privacyPolicyURL?.absoluteString == "https://acme.fr/confidentialite")
        #expect(c.companyName == "Acme SAS")
    }

    @Test func lienLegalNonHttpIgnore() {
        var bad = config
        bad["legal"] = ["privacy_policy_url": "javascript:alert(1)"]
        #expect(ConsentScreenContent(config: bad, preferredLanguages: ["fr"]).privacyPolicyURL == nil)
    }

    @Test func toutRefuserEtToutAccepterCouvrentLesMemesCategories() {
        let c = ConsentScreenContent(config: [:], preferredLanguages: ["fr"])
        #expect(c.choice(acceptAll: false) == [.analytics: false, .marketing: false, .preferences: false])
        #expect(c.choice(acceptAll: true) == [.analytics: true, .marketing: true, .preferences: true])
    }

    @Test func chaqueLangueIntegreeEstComplete() {
        for (lang, t) in BuiltInTexts.all {
            #expect(t.language == lang)
            for value in [t.title, t.description, t.acceptAll, t.rejectAll, t.customize, t.save, t.privacyPolicy, t.necessary] {
                #expect(!value.isEmpty, "\(lang)")
            }
            #expect(Set(t.categories.keys) == Set(ConsentCategory.allCases), "\(lang)")
        }
    }
}

// La façade est un singleton : ce test vit dans la suite sérialisée.
extension FlowConsentFacadeTests {
    @Test func ecranEnregistreLeChoixEtEnvoieLaPreuve() async throws {
        _ = freshFacade()
        let c = ConsentScreenContent(config: [:], preferredLanguages: ["fr"])
        let decision = c.apply([.analytics: true])
        #expect(decision.hasValidConsent)
        #expect(decision.can("analytics"))
        #expect(!decision.can("marketing"))
        let body = try await trackBody()
        #expect(body["action"] as? String == "accept")
    }
}

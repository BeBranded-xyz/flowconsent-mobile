// Copied from Sources/FlowConsent/ConsentScreen.swift by scripts/sync-wrappers.sh. Do not edit.
/// Écran de consentement prêt à l'emploi (v0.3).
///
/// Le SDK n'imposait pas d'UI : chaque app recodait son écran, et c'est là que
/// les erreurs se commettent (refus caché derrière « Personnaliser », cases
/// pré-cochées, bouton « Accepter » seul en couleur). Cet écran applique les
/// règles de la bannière web : « Tout accepter » et « Tout refuser » de même
/// poids au premier niveau, aucune catégorie cochée d'avance, lien vers la
/// politique de confidentialité, textes du Builder dans la langue de l'appareil.
///
/// `ConsentScreenContent` porte toute la logique (textes, catégories,
/// actions) sans SwiftUI, pour être testée ; `FlowConsentView` n'est que
/// l'affichage. Miroir de `ConsentScreenContent` côté Kotlin (:core).
import Foundation

/// Catégories proposées au visiteur, dans l'ordre d'affichage.
public enum ConsentCategory: String, CaseIterable {
    case analytics, marketing, preferences
}

/// Textes de l'écran, déjà résolus dans une langue.
public struct ConsentScreenTexts: Equatable {
    public let language: String
    public let title: String
    public let description: String
    public let acceptAll: String
    public let rejectAll: String
    public let customize: String
    public let save: String
    public let privacyPolicy: String
    public let necessary: String
    public let categories: [ConsentCategory: String]
}

/// Contenu de l'écran : textes, catégories utiles, lien légal, et les trois
/// actions possibles traduites en appel à `setConsent`.
public struct ConsentScreenContent {
    public let texts: ConsentScreenTexts
    /// Catégories réellement utilisées par les services de la bannière.
    public let categories: [ConsentCategory]
    public let privacyPolicyURL: URL?
    public let companyName: String?

    /// - Parameters:
    ///   - config: la réponse de GET /config (`RemoteConfig.raw`), ou `[:]`
    ///     si elle n'a pas pu être chargée (textes intégrés, trois catégories).
    ///   - preferredLanguages: langues de l'appareil, par ordre de préférence.
    public init(config: [String: Any], preferredLanguages: [String] = Locale.preferredLanguages) {
        texts = ConsentScreenContent.resolveTexts(config: config, preferredLanguages: preferredLanguages)
        categories = ConsentScreenContent.usedCategories(config: config)
        // Identité légale du Builder, renvoyée par GET /config sous `legal`.
        let legal = config["legal"] as? [String: Any] ?? [:]
        privacyPolicyURL = (legal["privacy_policy_url"] as? String).flatMap { s in
            guard let url = URL(string: s), url.scheme == "https" || url.scheme == "http" else { return nil }
            return url
        }
        companyName = (legal["company_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Choix envoyé pour « Tout accepter », « Tout refuser » ou les bascules.
    public func choice(acceptAll: Bool) -> [ConsentCategory: Bool] {
        Dictionary(uniqueKeysWithValues: categories.map { ($0, acceptAll) })
    }

    /// Enregistre un choix (bascules du second niveau, ou tout/rien).
    /// Une catégorie absente de l'écran est refusée.
    @discardableResult
    public func apply(_ choice: [ConsentCategory: Bool]) -> ConsentDecision {
        FlowConsent.setConsent(
            analytics: choice[.analytics] ?? false,
            marketing: choice[.marketing] ?? false,
            preferences: choice[.preferences] ?? false
        )
    }

    // MARK: - Résolution

    static func usedCategories(config: [String: Any]) -> [ConsentCategory] {
        guard let services = config["services"] as? [String: Any], !services.isEmpty else {
            return ConsentCategory.allCases
        }
        var used = Set<ConsentCategory>()
        for case let svc as [String: Any] in services.values {
            if (svc["enabled"] as? Bool) == false { continue }
            if let raw = svc["category"] as? String, let category = ConsentCategory(rawValue: raw) {
                used.insert(category)
            }
        }
        // Que des services nécessaires : rien à demander, mais l'écran garde
        // au moins une catégorie pour rester un vrai choix s'il est affiché.
        if used.isEmpty { return [.analytics] }
        return ConsentCategory.allCases.filter { used.contains($0) }
    }

    static func resolveTexts(config: [String: Any], preferredLanguages: [String]) -> ConsentScreenTexts {
        let translations = config["translations"] as? [String: [String: Any]] ?? [:]
        let configLanguage = (config["language"] as? String)?.lowercased()
        let wanted = preferredLanguages.map { String($0.prefix(2)).lowercased() }
        let available = Set(translations.keys).union(BuiltInTexts.all.keys).union(configLanguage.map { [$0] } ?? [])
        let language = wanted.first(where: available.contains) ?? configLanguage ?? "en"

        let builtIn = BuiltInTexts.all[language] ?? BuiltInTexts.all["en"]!
        let tr = translations[language] ?? [:]
        let isConfigLanguage = language == configLanguage
        let buttons = config["buttons"] as? [String: Any] ?? [:]

        func text(_ key: String, _ fallback: String) -> String {
            if let s = tr[key] as? String, !s.isEmpty { return s }
            return fallback
        }
        func top(_ key: String) -> String? {
            guard isConfigLanguage, let s = config[key] as? String, !s.isEmpty else { return nil }
            return s
        }
        func button(_ key: String) -> String? {
            guard isConfigLanguage, let b = buttons[key] as? [String: Any],
                  let s = b["text"] as? String, !s.isEmpty else { return nil }
            return s
        }

        return ConsentScreenTexts(
            language: language,
            title: text("title", top("title") ?? builtIn.title),
            description: text("description", top("description") ?? builtIn.description),
            acceptAll: text("accept_button", button("accept") ?? builtIn.acceptAll),
            rejectAll: text("reject_button", button("reject") ?? builtIn.rejectAll),
            customize: text("preferences_button", button("preferences") ?? builtIn.customize),
            save: builtIn.save,
            privacyPolicy: builtIn.privacyPolicy,
            necessary: builtIn.necessary,
            categories: builtIn.categories
        )
    }
}

/// Textes intégrés, utilisés quand le Builder n'en fournit pas.
enum BuiltInTexts {
    static func make(
        _ language: String, _ title: String, _ description: String, _ accept: String, _ reject: String,
        _ customize: String, _ save: String, _ privacy: String, _ necessary: String,
        _ analytics: String, _ marketing: String, _ preferences: String
    ) -> ConsentScreenTexts {
        ConsentScreenTexts(
            language: language, title: title, description: description, acceptAll: accept, rejectAll: reject,
            customize: customize, save: save, privacyPolicy: privacy, necessary: necessary,
            categories: [.analytics: analytics, .marketing: marketing, .preferences: preferences]
        )
    }

    static let all: [String: ConsentScreenTexts] = [
        "en": make("en", "Your privacy", "We use trackers to measure our audience and personalise advertising. You can accept them, reject them or choose.",
                   "Accept all", "Reject all", "Customise", "Save my choices", "Privacy policy", "Necessary (always on)",
                   "Audience measurement", "Advertising", "Preferences"),
        "fr": make("fr", "Votre vie privée", "Nous utilisons des traceurs pour mesurer notre audience et personnaliser la publicité. Vous pouvez les accepter, les refuser ou choisir.",
                   "Tout accepter", "Tout refuser", "Personnaliser", "Enregistrer mes choix", "Politique de confidentialité", "Nécessaires (toujours actifs)",
                   "Mesure d’audience", "Publicité", "Préférences"),
        "es": make("es", "Tu privacidad", "Usamos rastreadores para medir nuestra audiencia y personalizar la publicidad. Puedes aceptarlos, rechazarlos o elegir.",
                   "Aceptar todo", "Rechazar todo", "Personalizar", "Guardar mis opciones", "Política de privacidad", "Necesarias (siempre activas)",
                   "Medición de audiencia", "Publicidad", "Preferencias"),
        "de": make("de", "Ihre Privatsphäre", "Wir verwenden Tracker, um unsere Reichweite zu messen und Werbung zu personalisieren. Sie können sie akzeptieren, ablehnen oder auswählen.",
                   "Alle akzeptieren", "Alle ablehnen", "Anpassen", "Auswahl speichern", "Datenschutzerklärung", "Notwendig (immer aktiv)",
                   "Reichweitenmessung", "Werbung", "Präferenzen"),
        "it": make("it", "La tua privacy", "Usiamo tracker per misurare il nostro pubblico e personalizzare la pubblicità. Puoi accettarli, rifiutarli o scegliere.",
                   "Accetta tutto", "Rifiuta tutto", "Personalizza", "Salva le mie scelte", "Informativa sulla privacy", "Necessari (sempre attivi)",
                   "Misurazione del pubblico", "Pubblicità", "Preferenze"),
        "pt": make("pt", "Sua privacidade", "Usamos rastreadores para medir nossa audiência e personalizar a publicidade. Você pode aceitá-los, recusá-los ou escolher.",
                   "Aceitar tudo", "Recusar tudo", "Personalizar", "Salvar minhas escolhas", "Política de privacidade", "Necessários (sempre ativos)",
                   "Medição de audiência", "Publicidade", "Preferências"),
        "nl": make("nl", "Uw privacy", "We gebruiken trackers om ons bereik te meten en advertenties te personaliseren. U kunt ze accepteren, weigeren of kiezen.",
                   "Alles accepteren", "Alles weigeren", "Aanpassen", "Mijn keuzes opslaan", "Privacybeleid", "Noodzakelijk (altijd aan)",
                   "Bereikmeting", "Advertenties", "Voorkeuren"),
    ]
}

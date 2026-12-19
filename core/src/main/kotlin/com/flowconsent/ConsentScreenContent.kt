package com.flowconsent

import org.json.JSONObject

/**
 * Contenu de l'écran de consentement prêt à l'emploi (v0.3) : textes résolus
 * dans la langue de l'appareil, catégories utilisées par la bannière, lien
 * légal. Aucune dépendance Android : l'écran Compose (:android-compose) n'est
 * que l'affichage. Miroir exact de `ConsentScreenContent` côté Swift.
 *
 * Règles de la bannière web : « Tout accepter » et « Tout refuser » de même
 * poids au premier niveau, rien de coché d'avance, politique de
 * confidentialité accessible, textes du Builder sinon textes intégrés.
 */
enum class ConsentCategory(val id: String) {
    ANALYTICS("analytics"), MARKETING("marketing"), PREFERENCES("preferences");

    companion object {
        fun fromId(id: String?): ConsentCategory? = entries.firstOrNull { it.id == id }
    }
}

data class ConsentScreenTexts(
    val language: String,
    val title: String,
    val description: String,
    val acceptAll: String,
    val rejectAll: String,
    val customize: String,
    val save: String,
    val privacyPolicy: String,
    val necessary: String,
    val categories: Map<ConsentCategory, String>,
)

class ConsentScreenContent(
    /** Réponse de GET /config (`RemoteConfig.raw`), ou objet vide : textes intégrés. */
    config: JSONObject,
    /** Langues de l'appareil, par ordre de préférence (« fr-FR », « en »). */
    preferredLanguages: List<String>,
) {
    val texts: ConsentScreenTexts = resolveTexts(config, preferredLanguages)
    val categories: List<ConsentCategory> = usedCategories(config)
    // Identité légale du Builder, renvoyée par GET /config sous `legal`.
    private val legal = config.optJSONObject("legal") ?: JSONObject()
    val privacyPolicyUrl: String? = legal.optString("privacy_policy_url", "")
        .takeIf { it.startsWith("https://") || it.startsWith("http://") }
    val companyName: String? = legal.optString("company_name", "").ifEmpty { null }

    /** Choix « Tout accepter » (true) ou « Tout refuser » (false). */
    fun choice(acceptAll: Boolean): Map<ConsentCategory, Boolean> = categories.associateWith { acceptAll }

    companion object {
        internal fun usedCategories(config: JSONObject): List<ConsentCategory> {
            val services = config.optJSONObject("services")
            if (services == null || services.length() == 0) return ConsentCategory.entries.toList()
            val used = mutableSetOf<ConsentCategory>()
            for (key in services.keys()) {
                val svc = services.optJSONObject(key) ?: continue
                if (svc.has("enabled") && !svc.optBoolean("enabled", true)) continue
                ConsentCategory.fromId(svc.optString("category", ""))?.let { used += it }
            }
            if (used.isEmpty()) return listOf(ConsentCategory.ANALYTICS)
            return ConsentCategory.entries.filter { it in used }
        }

        internal fun resolveTexts(config: JSONObject, preferredLanguages: List<String>): ConsentScreenTexts {
            val translations = config.optJSONObject("translations") ?: JSONObject()
            val configLanguage = config.optString("language", "").lowercase().ifEmpty { null }
            val available = translations.keys().asSequence().toSet() + BuiltInTexts.all.keys + listOfNotNull(configLanguage)
            val language = preferredLanguages.map { it.take(2).lowercase() }.firstOrNull { it in available }
                ?: configLanguage ?: "en"

            val builtIn = BuiltInTexts.all[language] ?: BuiltInTexts.all.getValue("en")
            val tr = translations.optJSONObject(language) ?: JSONObject()
            val isConfigLanguage = language == configLanguage
            val buttons = config.optJSONObject("buttons") ?: JSONObject()

            fun text(key: String, fallback: String) = tr.optString(key, "").ifEmpty { fallback }
            fun top(key: String) = if (isConfigLanguage) config.optString(key, "").ifEmpty { null } else null
            fun button(key: String) =
                if (isConfigLanguage) buttons.optJSONObject(key)?.optString("text", "")?.ifEmpty { null } else null

            return builtIn.copy(
                title = text("title", top("title") ?: builtIn.title),
                description = text("description", top("description") ?: builtIn.description),
                acceptAll = text("accept_button", button("accept") ?: builtIn.acceptAll),
                rejectAll = text("reject_button", button("reject") ?: builtIn.rejectAll),
                customize = text("preferences_button", button("preferences") ?: builtIn.customize),
            )
        }
    }
}

/** Textes intégrés, identiques à ceux du SDK iOS. */
object BuiltInTexts {
    private fun make(
        language: String, title: String, description: String, accept: String, reject: String,
        customize: String, save: String, privacy: String, necessary: String,
        analytics: String, marketing: String, preferences: String,
    ) = ConsentScreenTexts(
        language, title, description, accept, reject, customize, save, privacy, necessary,
        mapOf(
            ConsentCategory.ANALYTICS to analytics,
            ConsentCategory.MARKETING to marketing,
            ConsentCategory.PREFERENCES to preferences,
        ),
    )

    val all: Map<String, ConsentScreenTexts> = mapOf(
        "en" to make("en", "Your privacy", "We use trackers to measure our audience and personalise advertising. You can accept them, reject them or choose.",
            "Accept all", "Reject all", "Customise", "Save my choices", "Privacy policy", "Necessary (always on)",
            "Audience measurement", "Advertising", "Preferences"),
        "fr" to make("fr", "Votre vie privée", "Nous utilisons des traceurs pour mesurer notre audience et personnaliser la publicité. Vous pouvez les accepter, les refuser ou choisir.",
            "Tout accepter", "Tout refuser", "Personnaliser", "Enregistrer mes choix", "Politique de confidentialité", "Nécessaires (toujours actifs)",
            "Mesure d’audience", "Publicité", "Préférences"),
        "es" to make("es", "Tu privacidad", "Usamos rastreadores para medir nuestra audiencia y personalizar la publicidad. Puedes aceptarlos, rechazarlos o elegir.",
            "Aceptar todo", "Rechazar todo", "Personalizar", "Guardar mis opciones", "Política de privacidad", "Necesarias (siempre activas)",
            "Medición de audiencia", "Publicidad", "Preferencias"),
        "de" to make("de", "Ihre Privatsphäre", "Wir verwenden Tracker, um unsere Reichweite zu messen und Werbung zu personalisieren. Sie können sie akzeptieren, ablehnen oder auswählen.",
            "Alle akzeptieren", "Alle ablehnen", "Anpassen", "Auswahl speichern", "Datenschutzerklärung", "Notwendig (immer aktiv)",
            "Reichweitenmessung", "Werbung", "Präferenzen"),
        "it" to make("it", "La tua privacy", "Usiamo tracker per misurare il nostro pubblico e personalizzare la pubblicità. Puoi accettarli, rifiutarli o scegliere.",
            "Accetta tutto", "Rifiuta tutto", "Personalizza", "Salva le mie scelte", "Informativa sulla privacy", "Necessari (sempre attivi)",
            "Misurazione del pubblico", "Pubblicità", "Preferenze"),
        "pt" to make("pt", "Sua privacidade", "Usamos rastreadores para medir nossa audiência e personalizar a publicidade. Você pode aceitá-los, recusá-los ou escolher.",
            "Aceitar tudo", "Recusar tudo", "Personalizar", "Salvar minhas escolhas", "Política de privacidade", "Necessários (sempre ativos)",
            "Medição de audiência", "Publicidade", "Preferências"),
        "nl" to make("nl", "Uw privacy", "We gebruiken trackers om ons bereik te meten en advertenties te personaliseren. U kunt ze accepteren, weigeren of kiezen.",
            "Alles accepteren", "Alles weigeren", "Aanpassen", "Mijn keuzes opslaan", "Privacybeleid", "Noodzakelijk (altijd aan)",
            "Bereikmeting", "Advertenties", "Voorkeuren"),
    )
}

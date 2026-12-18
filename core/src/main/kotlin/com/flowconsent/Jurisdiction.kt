/**
 * Juridiction du visiteur, résolue par le serveur (GET /config, même source
 * que la bannière web) et règles qui en découlent pour l'app. Pur JVM : la
 * façade Android s'en sert, les tests du cœur la vérifient.
 */
package com.flowconsent

import org.json.JSONArray
import org.json.JSONObject

data class Jurisdiction(
    val code: String?,
    val country: String?,
    /** "opt-in" (choix requis avant tout traceur) ou "opt-out" (US, etc.). */
    val consentModel: String?,
    val regulation: String?,
    val bannerRequired: Boolean,
    val rejectOneClick: Boolean,
    val gpcRequired: Boolean,
    val maxConsentDays: Int?,
    /** Pays inconnu : règle la plus stricte appliquée. */
    val isFallback: Boolean,
    /** Réponse forcée par debugCountry : jamais en production. */
    val isDebug: Boolean,
) {
    companion object {
        /** `null` si le Worker est antérieur à v0.2 (pas de clé jurisdiction). */
        fun fromJson(json: JSONObject?): Jurisdiction? {
            if (json == null) return null
            fun str(k: String) = (json.opt(k) as? String)?.takeIf { it.isNotEmpty() }
            fun bool(k: String, default: Boolean) = json.opt(k) as? Boolean ?: default
            return Jurisdiction(
                code = str("code"),
                country = str("country"),
                consentModel = str("consent_model"),
                regulation = str("regulation"),
                bannerRequired = bool("banner_required", true),
                rejectOneClick = bool("reject_one_click", false),
                gpcRequired = bool("gpc_required", false),
                maxConsentDays = (json.opt("max_consent_days") as? Number)?.toInt(),
                isFallback = bool("is_fallback", false),
                isDebug = bool("debug", false),
            )
        }
    }
}

object ConsentRules {
    /**
     * L'écran de consentement doit-il s'afficher ? Vrai sans choix valide,
     * sauf si le pays du visiteur n'en exige pas. Sans juridiction connue :
     * on demande (prudence).
     */
    fun shouldShowConsentScreen(decision: ConsentDecision, jurisdiction: Jurisdiction?): Boolean {
        if (decision.hasValidConsent) return false
        if (jurisdiction == null) return true
        return jurisdiction.bannerRequired || jurisdiction.consentModel == "opt-in"
    }

    /** Plafond du pays (ex. 6 mois) s'il est plus court que celui demandé. */
    fun effectiveMaxAgeDays(requested: Int, jurisdiction: Jurisdiction?): Int {
        val cap = jurisdiction?.maxConsentDays ?: return requested
        return if (cap in 1 until requested) cap else requested
    }

    /**
     * Pont WebView : script à exécuter au début du document pour que la
     * bannière web reconnaisse le choix fait dans l'app. La valeur est un
     * littéral JSON : aucun contenu ne peut casser le script. `null` sans choix.
     */
    fun webViewBootstrapScript(storedRecord: String?): String? {
        if (storedRecord.isNullOrEmpty()) return null
        val array = JSONArray().put(storedRecord).toString()
        val literal = array.substring(1, array.length - 1)
        return "(function(){try{var v=$literal;localStorage.setItem('cookie_consent',v);" +
            "document.cookie='cookie_consent='+encodeURIComponent(v)+'; path=/; max-age=34128000; SameSite=Lax'" +
            "+(location.protocol==='https:'?'; Secure':'');}catch(e){}})();"
    }
}

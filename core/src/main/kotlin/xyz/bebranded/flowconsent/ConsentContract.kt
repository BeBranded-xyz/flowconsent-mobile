/**
 * Moteur du contrat de consentement FlowConsent v1 — port Kotlin du
 * server-sdk (packages/flowconsent-server-sdk). Toute divergence de
 * comportement est un bug : les deux implémentations passent le même jeu de
 * fixtures (contract-fixtures/v1.json), qui est le contrat exécutable.
 *
 * Refus par défaut : tout état dégradé (absence, illisible, périmé, config
 * changée) rend une décision "tout refusé" avec une raison explicite.
 */
package xyz.bebranded.flowconsent

import org.json.JSONObject
import java.net.URLDecoder

enum class ConsentReason(val wire: String) {
    /** Enregistrement présent, valide, non périmé : la décision reflète le choix. */
    OK("ok"),
    /** Aucun enregistrement : le visiteur n'a pas (encore) choisi. */
    NO_COOKIE("no_cookie"),
    /** Enregistrement illisible (JSON invalide, structure inattendue). */
    MALFORMED("malformed"),
    /** Format antérieur au contrat (sans configHash ou sans horodatage). */
    LEGACY_FORMAT("legacy_format"),
    /** Choix plus vieux que maxAgeDays : périmé. */
    EXPIRED("expired"),
    /** La configuration a changé depuis le choix : re-consentement requis. */
    VERSION_MISMATCH("version_mismatch"),
    /** Global Privacy Control actif : analytics et marketing refusés. */
    GPC("gpc"),
}

data class ConsentDecision(
    /** Décision par catégorie : functional, analytics, marketing, preferences. */
    val allowed: Map<String, Boolean>,
    /** Décision par service quand l'enregistrement la porte. */
    val services: Map<String, Boolean>,
    val reason: ConsentReason,
    /** true seulement quand la décision vient d'un choix visiteur valide (OK ou GPC). */
    val hasValidConsent: Boolean,
    /** Date du choix (epoch ms), si connue. */
    val decidedAtMs: Long?,
    /** Pseudonyme stable du visiteur (celui des journaux et webhooks), si connu. */
    val visitorId: String?,
    /** Empreinte de la configuration au moment du choix (re-consentement). */
    val configHash: String?,
) {
    /** decision.can("analytics") ou decision.can("google-analytics"). Refus par défaut. */
    fun can(categoryOrServiceId: String): Boolean =
        allowed[categoryOrServiceId] ?: (services[categoryOrServiceId] == true)
}

data class ReadConsentOptions(
    /** Péremption du choix, en jours. Défaut 395 (13 mois, plafond CNIL). */
    val maxAgeDays: Int = 395,
    /** Global Privacy Control : refuser analytics et marketing quel que soit le choix. */
    val gpc: Boolean = false,
    /** Empreinte attendue (config_hash de GET /config) : différente => VERSION_MISMATCH. */
    val expectedConfigHash: String? = null,
    /** Horloge injectable pour les tests. */
    val nowMs: () -> Long = System::currentTimeMillis,
)

object ConsentContract {
    const val STORAGE_KEY = "flowconsent_consent"
    private const val COOKIE_NAME = "cookie_consent"

    private val DENIED = mapOf(
        "functional" to true,
        "analytics" to false,
        "marketing" to false,
        "preferences" to false,
    )

    /**
     * Lit une décision depuis le contenu du stockage local (ou, à l'identique
     * du server-sdk, un en-tête Cookie complet — c'est ce qui permet aux
     * fixtures d'être partagées telles quelles).
     */
    fun parse(rawValue: String?, options: ReadConsentOptions = ReadConsentOptions()): ConsentDecision {
        val value = rawValue?.let(::extractValue)
            ?: return denied(if (options.gpc) ConsentReason.GPC else ConsentReason.NO_COOKIE)

        val json = try {
            JSONObject(tryDecode(value))
        } catch (_: Exception) {
            return denied(ConsentReason.MALFORMED)
        }

        val prefs = json.opt("preferences") as? JSONObject
            ?: return denied(ConsentReason.MALFORMED)

        // Le contrat v1 exige configHash : c'est lui qui invalide le choix
        // quand la configuration change.
        val configHash = (json.opt("configHash") as? String)?.takeIf { it.isNotEmpty() }
            ?: return denied(ConsentReason.LEGACY_FORMAT)

        val visitorId = json.opt("userId") as? String
        val timestamp = (json.opt("timestamp") as? Number)?.toLong()

        fun deniedWithMeta(reason: ConsentReason) = denied(reason).copy(
            visitorId = visitorId,
            configHash = configHash,
            decidedAtMs = timestamp,
        )

        if (options.expectedConfigHash != null && configHash != options.expectedConfigHash) {
            return deniedWithMeta(ConsentReason.VERSION_MISMATCH)
        }

        if (timestamp == null) {
            // Pas d'horodatage : impossible de prouver la fraîcheur du choix.
            return deniedWithMeta(ConsentReason.LEGACY_FORMAT)
        }
        val ageMs = options.nowMs() - timestamp
        if (ageMs > options.maxAgeDays * 86_400_000L || ageMs < 0) {
            return deniedWithMeta(ConsentReason.EXPIRED)
        }

        // Comparaisons strictes, comme le `=== true` du server-sdk : une
        // valeur non booléenne ne vaut jamais accord.
        val allowed = mutableMapOf(
            "functional" to (prefs.opt("functional") != false),
            "analytics" to (prefs.opt("analytics") == true),
            "marketing" to (prefs.opt("marketing") == true),
            "preferences" to (prefs.opt("preferences") == true),
        )

        val services = mutableMapOf<String, Boolean>()
        (prefs.opt("services") as? JSONObject)?.let { svc ->
            for (key in svc.keys()) services[key] = svc.opt(key) == true
        }

        if (options.gpc && (allowed["analytics"] == true || allowed["marketing"] == true)) {
            allowed["analytics"] = false
            allowed["marketing"] = false
            for (key in services.keys) services[key] = false
            return ConsentDecision(
                allowed, services, ConsentReason.GPC, hasValidConsent = true,
                decidedAtMs = timestamp, visitorId = visitorId, configHash = configHash,
            )
        }

        return ConsentDecision(
            allowed, services, ConsentReason.OK, hasValidConsent = true,
            decidedAtMs = timestamp, visitorId = visitorId, configHash = configHash,
        )
    }

    /**
     * Décision -> états Google Consent Mode v2, même mapping que la bannière
     * web (analytics -> analytics_storage ; marketing -> ad_storage +
     * ad_user_data + ad_personalization). À passer à
     * FirebaseAnalytics.setConsent.
     */
    fun toGoogleConsentMap(decision: ConsentDecision): Map<String, String> {
        fun grant(allowed: Boolean) = if (allowed) "granted" else "denied"
        val analytics = decision.allowed["analytics"] == true
        val marketing = decision.allowed["marketing"] == true
        return mapOf(
            "analytics_storage" to grant(analytics),
            "ad_storage" to grant(marketing),
            "ad_user_data" to grant(marketing),
            "ad_personalization" to grant(marketing),
        )
    }

    private fun denied(reason: ConsentReason) = ConsentDecision(
        allowed = DENIED,
        services = emptyMap(),
        reason = reason,
        hasValidConsent = reason == ConsentReason.OK || reason == ConsentReason.GPC,
        decidedAtMs = null,
        visitorId = null,
        configHash = null,
    )

    private fun extractValue(input: String): String? {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return null
        if (trimmed.contains("$COOKIE_NAME=")) {
            return trimmed.split(Regex(";\\s*"))
                .firstOrNull { it.startsWith("$COOKIE_NAME=") }
                ?.substring(COOKIE_NAME.length + 1)
        }
        if (trimmed.startsWith("{") || trimmed.startsWith("%7B") || trimmed.startsWith("%7b")) {
            return trimmed
        }
        return null
    }

    /**
     * Équivalent de decodeURIComponent : un « + » littéral reste un « + »
     * (URLDecoder seul le transformerait en espace, et divergerait du web).
     */
    private fun tryDecode(value: String): String = try {
        URLDecoder.decode(value.replace("+", "%2B"), Charsets.UTF_8)
    } catch (_: Exception) {
        value
    }
}

/**
 * Façade Android de FlowConsent : stockage local du contrat v1, config
 * distante (re-consentement par config_hash) et preuve de consentement via le
 * POST /track du Worker — le même que la bannière web, donc Consent Registry,
 * stats et webhooks fonctionnent sans code serveur ajouté.
 *
 * Le SDK décide et prouve ; il n'impose pas d'UI. L'app affiche son propre
 * écran et appelle setConsent().
 */
package com.flowconsent.android

import android.content.Context
import org.json.JSONObject
import com.flowconsent.ConsentContract
import com.flowconsent.ConsentDecision
import com.flowconsent.ConsentRules
import com.flowconsent.Jurisdiction
import com.flowconsent.ReadConsentOptions
import java.net.URLEncoder
import java.util.concurrent.CopyOnWriteArrayList
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.Executors

data class RemoteConfig(
    val configHash: String?,
    val consentModel: String?,
    /** Juridiction du visiteur ; null si le Worker est antérieur à v0.2. */
    val jurisdiction: Jurisdiction?,
    val raw: JSONObject,
)

object FlowConsent {
    const val SDK_VERSION = "0.2.0"
    private const val PREFS = "flowconsent"
    private lateinit var appContext: Context
    private lateinit var licenseCode: String
    private lateinit var workerUrl: String
    private val io = Executors.newSingleThreadExecutor()
    @Volatile private var remoteConfigHash: String? = null
    @Volatile private var jurisdiction: Jurisdiction? = null
    private val listeners = CopyOnWriteArrayList<(ConsentDecision) -> Unit>()

    fun configure(context: Context, licenseCode: String, workerUrl: String) {
        this.appContext = context.applicationContext
        this.licenseCode = licenseCode
        this.workerUrl = workerUrl.trimEnd('/')
    }

    /** Décision locale. Passe le config_hash distant s'il a été récupéré. */
    fun readConsent(options: ReadConsentOptions = ReadConsentOptions()): ConsentDecision {
        val stored = prefs().getString(ConsentContract.STORAGE_KEY, null)
        val withHash = if (options.expectedConfigHash == null && remoteConfigHash != null) {
            options.copy(expectedConfigHash = remoteConfigHash)
        } else options
        val opts = withHash.copy(
            maxAgeDays = ConsentRules.effectiveMaxAgeDays(withHash.maxAgeDays, jurisdiction),
        )
        return ConsentContract.parse(stored, opts)
    }

    /**
     * Enregistre le choix du visiteur, met à jour la décision locale et envoie
     * la preuve au Worker (asynchrone, best-effort : la preuve ne doit jamais
     * bloquer l'UI ni faire échouer le choix).
     */
    fun setConsent(
        analytics: Boolean,
        marketing: Boolean,
        preferences: Boolean = false,
        services: Map<String, Boolean> = emptyMap(),
    ): ConsentDecision {
        val record = JSONObject()
            .put("accepted", true)
            .put(
                "preferences",
                JSONObject()
                    .put("functional", true)
                    .put("analytics", analytics)
                    .put("marketing", marketing)
                    .put("preferences", preferences)
                    .put("services", JSONObject(services)),
            )
            .put("userId", visitorId())
            .put("configHash", remoteConfigHash ?: "unfetched")
            .put("timestamp", System.currentTimeMillis())
            .put("bannerVersion", "mobile-sdk/$SDK_VERSION")
        prefs().edit().putString(ConsentContract.STORAGE_KEY, record.toString()).apply()

        val granted = analytics || marketing || preferences || services.values.any { it }
        track(accepted = granted, record = record)
        return notify(readConsent())
    }

    /**
     * Retrait du consentement : aussi simple que de le donner (RGPD art. 7.3).
     * Enregistre un refus et l'envoie comme preuve, au lieu d'effacer.
     */
    fun withdrawConsent(): ConsentDecision =
        setConsent(analytics = false, marketing = false, preferences = false)

    fun clearConsent() {
        prefs().edit().remove(ConsentContract.STORAGE_KEY).apply()
        notify(readConsent())
    }

    /** L'écran de consentement doit-il s'afficher pour ce visiteur, dans son pays ? */
    fun shouldShowConsentScreen(): Boolean =
        ConsentRules.shouldShowConsentScreen(readConsent(), jurisdiction)

    /** Dernière juridiction reçue de GET /config. */
    val currentJurisdiction: Jurisdiction? get() = jurisdiction

    /** Carte pour FirebaseAnalytics.setConsent (Consent Mode v2). */
    fun googleConsentMap(): Map<String, String> = ConsentContract.toGoogleConsentMap(readConsent())

    /** Prévenu à chaque changement de décision (choix, retrait, effacement). */
    fun addChangeListener(listener: (ConsentDecision) -> Unit) { listeners += listener }

    fun removeChangeListener(listener: (ConsentDecision) -> Unit) { listeners -= listener }

    /**
     * Pont WebView : à exécuter au début du document (WebViewCompat
     * .addDocumentStartJavaScript) pour que la bannière web reconnaisse le
     * choix fait dans l'app et ne redemande pas. null sans choix enregistré.
     */
    fun webViewBootstrapScript(): String? =
        ConsentRules.webViewBootstrapScript(prefs().getString(ConsentContract.STORAGE_KEY, null))

    private fun notify(decision: ConsentDecision): ConsentDecision {
        for (listener in listeners) runCatching { listener(decision) }
        return decision
    }

    /**
     * GET /config : config_hash (re-consentement), juridiction, textes.
     * Bloquant — appeler hors main thread. `debugCountry` ("DE", "US-CA") :
     * géographie de test pour la QA, comme ConsentDebugSettings de Google UMP.
     */
    fun fetchRemoteConfig(debugCountry: String? = null): RemoteConfig {
        val query = debugCountry?.let { "?debug_country=" + URLEncoder.encode(it.uppercase(), "UTF-8") } ?: ""
        val conn = URL("$workerUrl/config$query").openConnection() as HttpURLConnection
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        val body = conn.inputStream.use { it.readBytes().decodeToString() }
        val json = JSONObject(body)
        val hash = json.optString("config_hash").takeIf { it.isNotEmpty() }
        val place = Jurisdiction.fromJson(json.optJSONObject("jurisdiction"))
        remoteConfigHash = hash
        jurisdiction = place
        return RemoteConfig(hash, json.optString("consent_model").takeIf { it.isNotEmpty() }, place, json)
    }

    /** Pseudonyme stable local (jamais IDFA/GAID), même rôle que le userId web. */
    private fun visitorId(): String {
        val existing = prefs().getString("visitor_id", null)
        if (existing != null) return existing
        val id = "user_" + UUID.randomUUID()
        prefs().edit().putString("visitor_id", id).apply()
        return id
    }

    private fun track(accepted: Boolean, record: JSONObject) {
        val payload = JSONObject()
            .put("userId", visitorId())
            .put("bannerId", licenseCode)
            .put("action", if (accepted) "accept" else "reject")
            .put("consent", record)
            .put("preferences", record.getJSONObject("preferences"))
            .put("configHash", record.optString("configHash"))
            .put("timestamp", record.getLong("timestamp"))
            .put("collectionMethod", "mobile-sdk")
            .put("platform", "android")
        io.execute {
            runCatching {
                val conn = URL("$workerUrl/track").openConnection() as HttpURLConnection
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.connectTimeout = 8000
                conn.readTimeout = 8000
                conn.outputStream.use { it.write(payload.toString().toByteArray()) }
                conn.inputStream.use { it.readBytes() }
            }
        }
    }

    private fun prefs() = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

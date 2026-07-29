/**
 * Façade Android de FlowConsent : stockage local du contrat v1, config
 * distante (re-consentement par config_hash) et preuve de consentement via le
 * POST /track du Worker — le même que la bannière web, donc Consent Registry,
 * stats et webhooks fonctionnent sans code serveur ajouté.
 *
 * Le SDK décide et prouve ; il n'impose pas d'UI. L'app affiche son propre
 * écran et appelle setConsent().
 */
package xyz.bebranded.flowconsent.android

import android.content.Context
import org.json.JSONObject
import xyz.bebranded.flowconsent.ConsentContract
import xyz.bebranded.flowconsent.ConsentDecision
import xyz.bebranded.flowconsent.ReadConsentOptions
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.Executors

data class RemoteConfig(
    val configHash: String?,
    val consentModel: String?,
    val raw: JSONObject,
)

object FlowConsent {
    private const val PREFS = "flowconsent"
    private lateinit var appContext: Context
    private lateinit var licenseCode: String
    private lateinit var workerUrl: String
    private val io = Executors.newSingleThreadExecutor()
    @Volatile private var remoteConfigHash: String? = null

    fun configure(context: Context, licenseCode: String, workerUrl: String) {
        this.appContext = context.applicationContext
        this.licenseCode = licenseCode
        this.workerUrl = workerUrl.trimEnd('/')
    }

    /** Décision locale. Passe le config_hash distant s'il a été récupéré. */
    fun readConsent(options: ReadConsentOptions = ReadConsentOptions()): ConsentDecision {
        val stored = prefs().getString(ConsentContract.STORAGE_KEY, null)
        val opts = if (options.expectedConfigHash == null && remoteConfigHash != null) {
            options.copy(expectedConfigHash = remoteConfigHash)
        } else options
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
            .put("bannerVersion", "mobile-sdk/0.1.0")
        prefs().edit().putString(ConsentContract.STORAGE_KEY, record.toString()).apply()

        track(accepted = analytics || marketing || preferences, record = record)
        return readConsent()
    }

    fun clearConsent() {
        prefs().edit().remove(ConsentContract.STORAGE_KEY).apply()
    }

    /** GET /config : config_hash (re-consentement), modèle, textes. Bloquant — appeler hors main thread. */
    fun fetchRemoteConfig(): RemoteConfig {
        val conn = URL("$workerUrl/config").openConnection() as HttpURLConnection
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        val body = conn.inputStream.use { it.readBytes().decodeToString() }
        val json = JSONObject(body)
        val hash = json.optString("config_hash").takeIf { it.isNotEmpty() }
        remoteConfigHash = hash
        return RemoteConfig(hash, json.optString("consent_model").takeIf { it.isNotEmpty() }, json)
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

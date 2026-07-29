/**
 * Le moteur Kotlin contre les vecteurs partagés du contrat v1 — le même
 * fichier que celui du server-sdk (vendorisé depuis
 * @flowconsent/server-sdk/contract-fixtures/v1.json). Si un cas échoue ici,
 * c'est une divergence de contrat entre les runtimes, jamais un détail.
 */
package xyz.bebranded.flowconsent

import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull

class ContractFixturesTest {

    private val fixtures = JSONObject(
        checkNotNull(javaClass.getResourceAsStream("/contract-fixtures/v1.json")) {
            "fixtures manquantes : re-vendoriser depuis le paquet npm @flowconsent/server-sdk"
        }.readBytes().decodeToString(),
    )

    @Test
    fun `le moteur passe tous les vecteurs du contrat v1`() {
        val nowDefault = fixtures.getLong("now_ms_default")
        val cases = fixtures.getJSONArray("cases")
        assertEquals(true, cases.length() >= 15, "jeu de fixtures suspicieusement court")

        for (i in 0 until cases.length()) {
            val case = cases.getJSONObject(i)
            val name = case.getString("name")
            val input = case.getJSONObject("input")
            val opts = input.optJSONObject("options") ?: JSONObject()
            val expected = case.getJSONObject("expected")

            val decision = ConsentContract.parse(
                if (input.isNull("cookie")) null else input.getString("cookie"),
                ReadConsentOptions(
                    maxAgeDays = opts.optInt("maxAgeDays", 395),
                    gpc = opts.optBoolean("gpc", false),
                    expectedConfigHash = opts.optString("expectedConfigHash").takeIf { it.isNotEmpty() },
                    nowMs = { opts.optLong("nowMs", nowDefault) },
                ),
            )

            assertEquals(expected.getString("reason"), decision.reason.wire, "[$name] reason")
            assertEquals(expected.getBoolean("hasValidConsent"), decision.hasValidConsent, "[$name] hasValidConsent")

            val expAllowed = expected.getJSONObject("allowed")
            for (key in expAllowed.keys()) {
                assertEquals(expAllowed.getBoolean(key), decision.allowed[key], "[$name] allowed.$key")
                assertEquals(expAllowed.getBoolean(key), decision.can(key), "[$name] can('$key')")
            }

            val expServices = expected.getJSONObject("services")
            assertEquals(expServices.length(), decision.services.size, "[$name] services (exhaustif)")
            for (key in expServices.keys()) {
                assertEquals(expServices.getBoolean(key), decision.services[key], "[$name] services.$key")
                assertEquals(expServices.getBoolean(key), decision.can(key), "[$name] can('$key')")
            }

            if (expected.has("visitorId")) {
                assertEquals(expected.getString("visitorId"), decision.visitorId, "[$name] visitorId")
            }
            if (expected.has("configHash")) {
                assertEquals(expected.getString("configHash"), decision.configHash, "[$name] configHash")
            }
        }
    }

    @Test
    fun `le mapping Google Consent Mode suit la doctrine de la banniere`() {
        val accepted = ConsentContract.parse(
            """{"accepted":true,"preferences":{"analytics":true,"marketing":false},"configHash":"cafe1234","timestamp":1784436000000}""",
            ReadConsentOptions(nowMs = { 1785300000000 }),
        )
        val map = ConsentContract.toGoogleConsentMap(accepted)
        assertEquals("granted", map["analytics_storage"])
        assertEquals("denied", map["ad_storage"])
        assertEquals("denied", map["ad_user_data"])
        assertEquals("denied", map["ad_personalization"])

        // Refus par défaut : sans enregistrement, tout est denied.
        val none = ConsentContract.parse(null)
        assertNotNull(ConsentContract.toGoogleConsentMap(none).values.all { it == "denied" })
    }
}

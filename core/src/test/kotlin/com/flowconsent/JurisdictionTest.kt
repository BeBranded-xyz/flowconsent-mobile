package com.flowconsent

import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class JurisdictionTest {
    private val none = ConsentContract.parse(null)

    @Test
    fun `lecture de la juridiction servie par config`() {
        val j = Jurisdiction.fromJson(JSONObject("""{"code":"EU","country":"FR","consent_model":"opt-in","banner_required":true,"max_consent_days":180}"""))
        assertNotNull(j)
        assertEquals("FR", j.country)
        assertEquals(180, j.maxConsentDays)
        assertFalse(j.isDebug)
        assertNull(Jurisdiction.fromJson(null))
    }

    @Test
    fun `ecran requis sans choix, sauf pays sans obligation`() {
        assertTrue(ConsentRules.shouldShowConsentScreen(none, null))
        val optOut = Jurisdiction.fromJson(JSONObject("""{"consent_model":"opt-out","banner_required":false}"""))
        assertFalse(ConsentRules.shouldShowConsentScreen(none, optOut))
        val optIn = Jurisdiction.fromJson(JSONObject("""{"consent_model":"opt-in","banner_required":false}"""))
        assertTrue(ConsentRules.shouldShowConsentScreen(none, optIn))
    }

    @Test
    fun `plafond du pays`() {
        val j = Jurisdiction.fromJson(JSONObject("""{"max_consent_days":180}"""))
        assertEquals(180, ConsentRules.effectiveMaxAgeDays(395, j))
        assertEquals(90, ConsentRules.effectiveMaxAgeDays(90, j))
        assertEquals(395, ConsentRules.effectiveMaxAgeDays(395, null))
    }

    @Test
    fun `script WebView, valeur echappee`() {
        assertNull(ConsentRules.webViewBootstrapScript(null))
        val script = ConsentRules.webViewBootstrapScript("""{"a":"x'</script>"}""")!!
        assertTrue(script.startsWith("(function(){try{var v=\""))
        assertTrue(script.contains("localStorage.setItem('cookie_consent',v)"))
        assertFalse(script.contains("v={"), "la valeur est une chaîne, pas un objet injecté")
    }
}

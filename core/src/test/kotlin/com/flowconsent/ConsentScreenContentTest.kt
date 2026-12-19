package com.flowconsent

import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Mêmes cas que ConsentScreenTests.swift : les deux SDK rendent le même écran. */
class ConsentScreenContentTest {
    private val config = JSONObject(
        """
        {
          "language": "fr",
          "title": "Vos données chez Acme",
          "description": "Acme mesure son audience.",
          "buttons": {"accept": {"text": "J'accepte"}, "reject": {"text": ""}, "preferences": {"text": "Choisir"}},
          "translations": {"en": {"title": "Your data at Acme", "accept_button": "I agree"}},
          "services": {
            "ga4": {"category": "analytics", "enabled": true},
            "stripe": {"category": "necessary", "enabled": true},
            "meta": {"category": "marketing", "enabled": false}
          },
          "legal": {"privacy_policy_url": "https://acme.fr/confidentialite", "company_name": "Acme SAS"}
        }
        """.trimIndent(),
    )

    @Test fun textesDuBuilderDansLaLangueDeLaBanniere() {
        val c = ConsentScreenContent(config, listOf("fr-FR"))
        assertEquals("fr", c.texts.language)
        assertEquals("Vos données chez Acme", c.texts.title)
        assertEquals("J'accepte", c.texts.acceptAll)
        assertEquals("Tout refuser", c.texts.rejectAll)
        assertEquals("Choisir", c.texts.customize)
    }

    @Test fun traductionPuisTexteIntegre() {
        val c = ConsentScreenContent(config, listOf("en-GB"))
        assertEquals("Your data at Acme", c.texts.title)
        assertEquals("I agree", c.texts.acceptAll)
        assertTrue(c.texts.description.startsWith("We use trackers"))
    }

    @Test fun langueInconnueRetombeSurLaLangueDeLaBanniere() {
        assertEquals("fr", ConsentScreenContent(config, listOf("ja-JP")).texts.language)
    }

    @Test fun sansConfigTextesIntegresEtTroisCategories() {
        val c = ConsentScreenContent(JSONObject(), listOf("de-DE"))
        assertEquals("Ihre Privatsphäre", c.texts.title)
        assertEquals(ConsentCategory.entries.toList(), c.categories)
        assertNull(c.privacyPolicyUrl)
    }

    @Test fun seulesLesCategoriesDesServicesActifs() {
        val c = ConsentScreenContent(config, listOf("fr"))
        assertEquals(listOf(ConsentCategory.ANALYTICS), c.categories)
        assertEquals("https://acme.fr/confidentialite", c.privacyPolicyUrl)
        assertEquals("Acme SAS", c.companyName)
    }

    @Test fun lienLegalNonHttpIgnore() {
        val bad = JSONObject(config.toString()).put("legal", JSONObject().put("privacy_policy_url", "javascript:alert(1)"))
        assertNull(ConsentScreenContent(bad, listOf("fr")).privacyPolicyUrl)
    }

    @Test fun toutAccepterEtToutRefuserCouvrentLesMemesCategories() {
        val c = ConsentScreenContent(JSONObject(), listOf("fr"))
        assertEquals(ConsentCategory.entries.associateWith { false }, c.choice(acceptAll = false))
        assertEquals(ConsentCategory.entries.associateWith { true }, c.choice(acceptAll = true))
    }

    @Test fun chaqueLangueIntegreeEstComplete() {
        for ((lang, t) in BuiltInTexts.all) {
            assertEquals(lang, t.language)
            listOf(t.title, t.description, t.acceptAll, t.rejectAll, t.customize, t.save, t.privacyPolicy, t.necessary)
                .forEach { assertTrue(it.isNotEmpty(), lang) }
            assertEquals(ConsentCategory.entries.toSet(), t.categories.keys)
        }
    }
}

package com.flowconsent.reactnative

import com.flowconsent.ConsentDecision
import com.flowconsent.ConsentScreenContent
import com.flowconsent.Jurisdiction
import com.flowconsent.android.RemoteConfig
import java.util.Locale
import org.json.JSONObject

/** Plain values for the bridge (Dart / JavaScript). Same keys as the iOS side. */
internal object FlowConsentBridge {
    fun map(d: ConsentDecision): Map<String, Any?> = mapOf(
        "allowed" to d.allowed,
        "services" to d.services,
        "reason" to d.reason.wire,
        "hasValidConsent" to d.hasValidConsent,
        "decidedAtMs" to d.decidedAtMs,
        "visitorId" to d.visitorId,
        "configHash" to d.configHash,
    )

    fun map(c: RemoteConfig): Map<String, Any?> = mapOf(
        "configHash" to c.configHash,
        "consentModel" to c.consentModel,
        "jurisdiction" to c.jurisdiction?.let(::map),
        "screen" to screen(c.raw),
    )

    private fun map(j: Jurisdiction): Map<String, Any?> = mapOf(
        "code" to j.code,
        "country" to j.country,
        "consentModel" to j.consentModel,
        "regulation" to j.regulation,
        "bannerRequired" to j.bannerRequired,
        "maxConsentDays" to j.maxConsentDays,
        "isDebug" to j.isDebug,
    )

    /** Texts, categories and legal link of the ready-made screen. */
    fun screen(config: JSONObject): Map<String, Any?> {
        val content = ConsentScreenContent(config, deviceLanguages())
        val t = content.texts
        return mapOf(
            "language" to t.language,
            "title" to t.title,
            "description" to t.description,
            "acceptAll" to t.acceptAll,
            "rejectAll" to t.rejectAll,
            "customize" to t.customize,
            "save" to t.save,
            "privacyPolicy" to t.privacyPolicy,
            "necessary" to t.necessary,
            "categories" to content.categories.map { mapOf("id" to it.id, "label" to (t.categories[it] ?: it.id)) },
            "privacyPolicyUrl" to content.privacyPolicyUrl,
            "companyName" to content.companyName,
        )
    }

    private fun deviceLanguages(): List<String> {
        val locales = android.os.LocaleList.getDefault()
        return (0 until locales.size()).map { locales[it].toLanguageTag() }.ifEmpty { listOf(Locale.getDefault().toLanguageTag()) }
    }
}

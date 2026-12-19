/**
 * Écran de consentement Compose prêt à l'emploi : affichage seul, la logique
 * (textes, catégories, lien légal) est dans `ConsentScreenContent` (:core,
 * testé). Miroir de `FlowConsentView` côté SwiftUI.
 *
 *     // Le plus court : l'écran s'affiche seul là où la loi l'exige.
 *     setContent { MyTheme { App(); FlowConsentGate() } }
 *
 *     // Ou à la demande (lien « Gérer mes cookies » des réglages) :
 *     FlowConsentScreen(config = remote.raw, onDone = { showPrivacy = false })
 */
package com.flowconsent.compose

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import android.os.LocaleList
import com.flowconsent.ConsentCategory
import com.flowconsent.ConsentDecision
import com.flowconsent.ConsentScreenContent
import com.flowconsent.android.FlowConsent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** Enregistre un choix ; une catégorie absente de l'écran est refusée. */
fun ConsentScreenContent.apply(choice: Map<ConsentCategory, Boolean>): ConsentDecision =
    FlowConsent.setConsent(
        analytics = choice[ConsentCategory.ANALYTICS] ?: false,
        marketing = choice[ConsentCategory.MARKETING] ?: false,
        preferences = choice[ConsentCategory.PREFERENCES] ?: false,
    )

/** Langues de l'appareil, par ordre de préférence. */
internal fun deviceLanguages(): List<String> {
    val locales = LocaleList.getAdjustedDefault()
    return (0 until locales.size()).map { locales.get(it).toLanguageTag() }
}

/**
 * L'écran lui-même.
 * @param config `RemoteConfig.raw`, ou `JSONObject()` : textes intégrés.
 * @param onDone appelé après l'enregistrement du choix.
 */
@Composable
fun FlowConsentScreen(
    config: JSONObject,
    modifier: Modifier = Modifier,
    onDone: (ConsentDecision) -> Unit = {},
) {
    val content = remember(config) { ConsentScreenContent(config, deviceLanguages()) }
    val texts = content.texts
    val uriHandler = LocalUriHandler.current
    var customizing by remember { mutableStateOf(false) }
    // Rien de coché d'avance : l'écran recueille un choix, il ne le présume pas.
    val choice = remember(content) { mutableStateMapOf<ConsentCategory, Boolean>().apply { putAll(content.choice(false)) } }

    fun finish(selection: Map<ConsentCategory, Boolean>) = onDone(content.apply(selection))

    Column(
        modifier.verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(texts.title, style = MaterialTheme.typography.titleLarge, modifier = Modifier.semantics { heading() })
        Text(texts.description, style = MaterialTheme.typography.bodyMedium)
        content.privacyPolicyUrl?.let { url ->
            TextButton(onClick = { uriHandler.openUri(url) }) { Text(texts.privacyPolicy) }
        }

        if (customizing) {
            Text(texts.necessary, style = MaterialTheme.typography.bodySmall)
            content.categories.forEach { category ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(texts.categories[category] ?: category.id, Modifier.weight(1f))
                    Switch(checked = choice[category] == true, onCheckedChange = { choice[category] = it })
                }
            }
        }

        // Accepter et refuser : même composant, même taille, même niveau.
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Button(onClick = { finish(content.choice(false)) }, Modifier.weight(1f)) { Text(texts.rejectAll) }
            Button(onClick = { finish(content.choice(true)) }, Modifier.weight(1f)) { Text(texts.acceptAll) }
        }
        if (customizing) {
            Button(onClick = { finish(choice.toMap()) }, Modifier.fillMaxWidth()) { Text(texts.save) }
        } else {
            TextButton(onClick = { customizing = true }, Modifier.fillMaxWidth()) { Text(texts.customize) }
        }
    }
}

/**
 * À poser une fois, après `FlowConsent.configure(...)` : charge la config,
 * puis affiche l'écran en dialogue si la juridiction du visiteur l'exige et
 * qu'aucun choix valide n'existe. Le dialogue ne se ferme ni par « retour »
 * ni par un appui à côté : fermer ne vaut ni acceptation ni refus.
 */
@Composable
fun FlowConsentGate(debugCountry: String? = null, onDone: (ConsentDecision) -> Unit = {}) {
    var config by remember { mutableStateOf<JSONObject?>(null) }
    var visible by remember { mutableStateOf(false) }

    LaunchedEffect(debugCountry) {
        // fetchRemoteConfig est bloquant. Config injoignable : écran quand
        // même s'il n'y a pas de choix valide (repli de shouldShowConsentScreen).
        val remote = withContext(Dispatchers.IO) { runCatching { FlowConsent.fetchRemoteConfig(debugCountry) }.getOrNull() }
        config = remote?.raw ?: JSONObject()
        visible = FlowConsent.shouldShowConsentScreen()
    }

    val current = config
    if (visible && current != null) {
        Dialog(
            onDismissRequest = {},
            properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false, usePlatformDefaultWidth = false),
        ) {
            Surface(Modifier.fillMaxWidth().padding(16.dp), shape = MaterialTheme.shapes.large) {
                FlowConsentScreen(current) { decision ->
                    visible = false
                    onDone(decision)
                }
            }
        }
    }
}

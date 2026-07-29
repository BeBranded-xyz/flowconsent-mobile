/**
 * Écran de recueil de consentement d'exemple (cadrage §4 point 5) : natif,
 * simple, à copier dans votre app et adapter à votre design system. Le SDK
 * décide et prouve ; l'UI reste la vôtre.
 *
 * Ce que la démo montre (critères de succès §10 du cadrage) :
 *  1. premier lancement → `readConsent().reason == no_cookie` (le « no_record »
 *     du cadrage) et consent map Google entièrement `denied` ;
 *  2. « Tout refuser » → preuve `action: reject, collectionMethod: mobile-sdk`
 *     envoyée à POST /track par la façade (visible dans le Consent Registry) ;
 *  3. « Tout accepter » → consent map `granted`, même preuve, webhooks
 *     existants déclenchés côté serveur sans code ajouté ;
 *  4. config de bannière changée → `version_mismatch` affiché → on redemande.
 */
package xyz.bebranded.flowconsent.demo

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import xyz.bebranded.flowconsent.ConsentContract
import xyz.bebranded.flowconsent.ConsentDecision
import xyz.bebranded.flowconsent.android.FlowConsent

// Remplacer par la licence de votre bannière et l'URL de son Worker
// (https://<licence>.consent.flowconsent.com). Avec ces valeurs de démo,
// GET /config échoue proprement et l'écran fonctionne quand même (hors
// re-consentement par config_hash).
private const val LICENSE_CODE = "demo-license"
private const val WORKER_URL = "https://demo-license.consent.flowconsent.com"

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        FlowConsent.configure(this, LICENSE_CODE, WORKER_URL)
        setContent {
            MaterialTheme {
                Surface(Modifier.fillMaxSize()) { DemoScreen() }
            }
        }
    }
}

/**
 * Point de branchement Firebase — LE cas d'usage n°1 du SDK. La démo
 * n'embarque pas Firebase (pas de google-services.json en CI) : elle affiche
 * le consent map à la place. Dans une vraie app, appeler ceci au démarrage
 * (avant tout logEvent) puis après chaque setConsent() :
 *
 *     val map = ConsentContract.toGoogleConsentMap(decision)
 *     fun status(v: String?) =
 *         if (v == "granted") FirebaseAnalytics.ConsentStatus.GRANTED
 *         else FirebaseAnalytics.ConsentStatus.DENIED
 *     Firebase.analytics.setConsent(
 *         mapOf(
 *             FirebaseAnalytics.ConsentType.ANALYTICS_STORAGE to status(map["analytics_storage"]),
 *             FirebaseAnalytics.ConsentType.AD_STORAGE to status(map["ad_storage"]),
 *             FirebaseAnalytics.ConsentType.AD_USER_DATA to status(map["ad_user_data"]),
 *             FirebaseAnalytics.ConsentType.AD_PERSONALIZATION to status(map["ad_personalization"]),
 *         )
 *     )
 *
 * Refus par défaut : au premier lancement (no_cookie) le map est entièrement
 * `denied`, donc aucun hit Firebase ne part avant un choix (critère 1).
 */
private fun applyGoogleConsent(decision: ConsentDecision): Map<String, String> =
    ConsentContract.toGoogleConsentMap(decision)

@Composable
private fun DemoScreen() {
    var decision by remember { mutableStateOf(FlowConsent.readConsent()) }
    var remoteHash by remember { mutableStateOf<String?>(null) }
    var configError by remember { mutableStateOf<String?>(null) }
    var lastAction by remember { mutableStateOf<String?>(null) }
    var customize by remember { mutableStateOf(false) }
    var analytics by remember { mutableStateOf(decision.can("analytics")) }
    var marketing by remember { mutableStateOf(decision.can("marketing")) }
    var preferencesCat by remember { mutableStateOf(decision.can("preferences")) }

    // GET /config hors main thread (fetchRemoteConfig est bloquant), puis
    // ré-évaluation : si la config a changé depuis le choix stocké, la
    // décision passe en version_mismatch et l'écran redemande (critère 4).
    LaunchedEffect(Unit) {
        withContext(Dispatchers.IO) {
            runCatching { FlowConsent.fetchRemoteConfig() }
                .onSuccess { remoteHash = it.configHash }
                .onFailure { configError = it.message ?: it.javaClass.simpleName }
        }
        decision = FlowConsent.readConsent()
    }

    fun choose(a: Boolean, m: Boolean, p: Boolean, label: String) {
        // setConsent stocke le contrat v1 ET envoie la preuve à POST /track
        // (asynchrone, best-effort) — critères 2 et 3.
        decision = FlowConsent.setConsent(analytics = a, marketing = m, preferences = p)
        lastAction = label
        customize = false
        // ← ici, dans une vraie app : Firebase.analytics.setConsent(...)
        applyGoogleConsent(decision)
    }

    val googleMap = applyGoogleConsent(decision)

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text("Vos données, votre choix", style = MaterialTheme.typography.headlineSmall)
        Text(
            "Cette app d'exemple utilise le SDK FlowConsent pour recueillir votre " +
                "consentement, l'appliquer aux SDK tiers (Google Consent Mode) et en " +
                "conserver la preuve. Tant que vous n'avez pas choisi, tout est refusé.",
            style = MaterialTheme.typography.bodyMedium,
        )

        Card {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Décision courante", style = MaterialTheme.typography.titleMedium)
                // Au premier lancement : no_cookie — c'est le « no_record » du
                // cadrage (aucun enregistrement, le visiteur n'a pas choisi).
                Text("reason = ${decision.reason.wire}")
                Text("hasValidConsent = ${decision.hasValidConsent}")
                decision.configHash?.let { Text("configHash (choix) = $it") }
                remoteHash?.let { Text("config_hash (distant) = $it") }
                configError?.let {
                    Text(
                        "GET /config indisponible ($it) — licence de démo, " +
                            "re-consentement par config_hash inactif",
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                HorizontalDivider(Modifier.padding(vertical = 4.dp))
                for ((category, allowed) in decision.allowed) {
                    Text("${if (allowed) "✓" else "✗"}  $category")
                }
            }
        }

        Card {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Google Consent Mode", style = MaterialTheme.typography.titleMedium)
                Text(
                    "Ce map se passe tel quel à FirebaseAnalytics.setConsent(...) — " +
                        "voir applyGoogleConsent() dans ce fichier.",
                    style = MaterialTheme.typography.bodySmall,
                )
                for ((key, value) in googleMap) {
                    Text("$key = $value")
                }
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Button(
                onClick = { choose(a = true, m = true, p = true, label = "accept") },
                modifier = Modifier.weight(1f),
            ) { Text("Tout accepter") }
            OutlinedButton(
                onClick = { choose(a = false, m = false, p = false, label = "reject") },
                modifier = Modifier.weight(1f),
            ) { Text("Tout refuser") }
        }
        TextButton(onClick = { customize = !customize }) { Text("Personnaliser") }

        if (customize) {
            Card {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    CategoryRow("Fonctionnel (toujours actif)", checked = true, enabled = false) {}
                    CategoryRow("Mesure d'audience (analytics)", analytics) { analytics = it }
                    CategoryRow("Marketing", marketing) { marketing = it }
                    CategoryRow("Préférences", preferencesCat) { preferencesCat = it }
                    Button(onClick = {
                        choose(analytics, marketing, preferencesCat, label = "custom")
                    }) { Text("Enregistrer mes choix") }
                }
            }
        }

        lastAction?.let {
            Text(
                "Preuve envoyée par la façade : POST $WORKER_URL/track " +
                    "(action: $it, collectionMethod: mobile-sdk, platform: android) — " +
                    "visible dans le Consent Registry, webhooks déclenchés côté serveur.",
                style = MaterialTheme.typography.bodySmall,
            )
        }

        TextButton(onClick = {
            FlowConsent.clearConsent()
            decision = FlowConsent.readConsent()
            lastAction = null
        }) { Text("Réinitialiser (rejouer le premier lancement)") }
    }
}

@Composable
private fun CategoryRow(
    label: String,
    checked: Boolean,
    enabled: Boolean = true,
    onChange: (Boolean) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange, enabled = enabled)
    }
}

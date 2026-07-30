# FlowConsent Mobile

SDK mobiles FlowConsent (Android, puis iOS) — **décision et preuve de
consentement**, pas d'UI imposée. Cadrage :
`flowapps/docs/plans/2026-07-29-flowconsent-sdk-mobile-cadrage.md`.

## Modules

- **`:core`** — moteur du contrat de consentement v1, Kotlin/JVM pur, zéro
  dépendance embarquée (`org.json` est fourni par Android). Port fidèle de
  `@flowconsent/server-sdk` : les deux passent le **même** jeu de fixtures
  (`core/src/test/resources/contract-fixtures/v1.json`, vendorisé depuis le
  paquet npm — ne jamais l'éditer ici).
- **`:android`** — stockage local (`flowconsent_consent`
  dans SharedPreferences), preuve `POST /track`
  (`collectionMethod: mobile-sdk`), config distante `GET /config`
  (re-consentement par `config_hash`).
- **`FlowConsentCore`** (Swift Package, cible `FlowConsentCore`) — même
  moteur en Swift pur, mêmes fixtures
  (`Tests/FlowConsentCoreTests/Resources/v1.json`).
- **`FlowConsent`** (Swift Package, cible `FlowConsent`) — façade iOS,
  miroir de `:android` : stockage local (`flowconsent_consent` dans
  UserDefaults), preuve `POST /track` (`collectionMethod: mobile-sdk`,
  `platform: ios`), config distante `GET /config` (re-consentement par
  `config_hash`), + doctrine ATT : `shouldRequestATT()` (RGPD d'abord, ATT
  seulement si marketing accepté, prompt jamais déclenché par le SDK) et
  `applyATTDenial()` (refus ATT ⇒ `marketing: false` local).

## Usage (cœur)

```kotlin
val decision = ConsentContract.parse(storedJson, ReadConsentOptions(
    expectedConfigHash = remoteConfig.configHash, // GET {workerUrl}/config
))
if (decision.can("analytics")) { /* ... */ }
firebaseAnalytics.setConsent(ConsentContract.toGoogleConsentMap(decision))
```

Refus par défaut : tout état dégradé (absence, illisible, périmé, config
changée) rend « tout refusé » avec une raison explicite (`reason`).

## Tests

```sh
gradle :core:test
```

La règle : une fixture existante ne se modifie jamais. Un cas qui casse =
une divergence de contrat entre runtimes, à corriger dans l'implémentation.
La synchro des copies vendorisées est vérifiée en CI par
`scripts/check-fixtures-sync.sh`.

## Distribution

Une release = un tag `vX.Y.Z`, qui pilote les deux canaux à la fois :
Maven Central (`com.flowconsent:flowconsent-core` /
`com.flowconsent:flowconsent-android`, via `release.yml`) et SPM (le tag
lui-même). Procédure complète, prérequis et secrets : `RELEASING.md`.

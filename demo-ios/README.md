# Démo iOS — écran de consentement natif (SwiftUI)

L'« UI d'exemple » du cadrage (§4 point 5) : un écran SwiftUI **copiable, pas
packagé**, qui consomme `FlowConsentCore`. Le SDK décide et prouve ; l'UI
reste la vôtre.

## Choix d'architecture (et pourquoi)

- L'écran (`Sources/FlowConsentDemoScreen/`) est packagé en **bibliothèque
  SPM** : c'est ce qui le rend compilable en CI macOS (`swift build
  --package-path demo-ios`) sans projet Xcode ni simulateur. Un `.pbxproj`
  committé serait invérifiable à moindre coût et source de conflits.
- L'app hôte (`@main`) est fournie comme **fichier à copier**
  (`App/FlowConsentDemoApp.swift`, hors compilation) + instructions ci-dessous.
- La façade iOS `FlowConsent` n'existe pas encore sur `main` (en cours sur une
  autre branche) : la démo code contre **FlowConsentCore seul**, avec une glue
  locale (`DemoConsentStore.swift` : UserDefaults, `GET /config`,
  `POST /track`). Quand la façade sera publiée, seul ce fichier de glue sera à
  remplacer — l'écran ne connaît que le store.

## Lancer

```sh
# Ce que fait la CI (compilation de l'écran, cible macOS) :
swift build --package-path demo-ios
```

Pour l'app complète sur simulateur/appareil :

1. Xcode > File > New > Project… > iOS > **App (SwiftUI)**.
2. File > Add Package Dependencies… > **Add Local…** > sélectionner le dossier
   `demo-ios/` (il tire `FlowConsentCore` par chemin depuis la racine du repo).
3. Remplacer le fichier App généré par `App/FlowConsentDemoApp.swift`.
4. Target > Info : ajouter **`NSUserTrackingUsageDescription`** (sinon le
   prompt ATT rend `.denied` sans s'afficher).
5. Remplacer `licenseCode`/`workerUrl` par une vraie bannière
   (`https://<licence>.consent.flowconsent.com`) pour voir la config distante,
   le Consent Registry et les webhooks en réel.

## Quoi observer (critères de succès du cadrage, §10)

| # | Critère | Où le voir dans la démo |
|---|---|---|
| 1 | Premier lancement : aucun hit, tout refusé | Carte « Décision courante » : `reason = no_cookie` (le `no_record` du cadrage : aucun enregistrement) ; carte « Google Consent Mode » : les 4 clés à `denied` |
| 2 | Refus → preuve `action: reject` | « Tout refuser » → `POST /track` (`collectionMethod: mobile-sdk`, `platform: ios`) ; entrée visible dans le Consent Registry |
| 3 | Acceptation → consent granted + webhook | « Tout accepter » → map à `granted` ; la même preuve `/track` déclenche les webhooks existants, zéro code serveur |
| 4 | Config changée → re-consentement | Modifiez la config de la bannière (le `config_hash` change) puis relancez : `reason = version_mismatch`, l'écran redemande |
| 5 | ATT seulement après acceptation marketing | Carte « App Tracking Transparency » : `shouldRequestATT()` reste `false` (bouton grisé) tant que le marketing n'est pas accepté ; après « Tout accepter », le bouton s'active et c'est **l'app** qui présente le prompt (jamais le SDK). Refus ATT → `marketing` repasse à `false` (doctrine §5, l'inverse n'est pas vrai) |

« Réinitialiser » efface l'enregistrement local pour rejouer le premier
lancement.

## Firebase : où brancher `setConsent`

La démo n'embarque pas Firebase : elle affiche le consent map produit par
`ConsentContract.toGoogleConsentMap(decision)`. Dans votre app (SPM
`firebase-ios-sdk`, produit `FirebaseAnalytics`) :

```swift
import FirebaseAnalytics

let map = ConsentContract.toGoogleConsentMap(decision)
func status(_ v: String?) -> ConsentStatus { v == "granted" ? .granted : .denied }
Analytics.setConsent([
    .analyticsStorage: status(map["analytics_storage"]),
    .adStorage: status(map["ad_storage"]),
    .adUserData: status(map["ad_user_data"]),
    .adPersonalization: status(map["ad_personalization"]),
])
```

À appeler au démarrage — avant tout `logEvent`, le map est entièrement
`denied` tant qu'aucun choix n'existe (refus par défaut) — puis après chaque
choix (le point de branchement est commenté dans `choose(...)` de
`ConsentDemoScreen.swift`).

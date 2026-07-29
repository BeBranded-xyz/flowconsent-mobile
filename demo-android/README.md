# Démo Android — écran de consentement natif (Compose)

L'« UI d'exemple » du cadrage (§4 point 5) : un écran Compose **copiable, pas
packagé**, branché sur la façade `FlowConsent` du module `:android`. Copiez
`MainActivity.kt` dans votre app et adaptez-le à votre design system — le SDK
décide et prouve, l'UI reste la vôtre.

## Lancer

```sh
./gradlew :demo-android:installDebug   # appareil/émulateur branché
# ou juste compiler (ce que fait la CI) :
./gradlew :demo-android:assembleDebug
```

Dans `MainActivity.kt`, remplacez `LICENSE_CODE` et `WORKER_URL` par la licence
d'une vraie bannière (`https://<licence>.consent.flowconsent.com`) pour voir la
config distante, le Consent Registry et les webhooks fonctionner en réel. Avec
les valeurs de démo, `GET /config` échoue proprement et l'écran reste
fonctionnel (sans re-consentement par `config_hash`).

## Quoi observer (critères de succès du cadrage, §10)

| # | Critère | Où le voir dans la démo |
|---|---|---|
| 1 | Premier lancement : aucun hit, tout refusé | Carte « Décision courante » : `reason = no_cookie` (le `no_record` du cadrage : aucun enregistrement) ; carte « Google Consent Mode » : les 4 clés à `denied` |
| 2 | Refus → preuve `action: reject` | « Tout refuser » → la façade envoie `POST /track` (`collectionMethod: mobile-sdk`, `platform: android`) ; entrée visible dans le Consent Registry |
| 3 | Acceptation → consent granted + webhook | « Tout accepter » → map à `granted` ; la même preuve `/track` déclenche les webhooks de consentement existants, zéro code serveur |
| 4 | Config changée → re-consentement | Modifiez la config de la bannière (le `config_hash` change) puis relancez : `reason = version_mismatch`, l'écran redemande |
| 5 | ATT après marketing (iOS) | Sans objet sur Android — voir `demo-ios/` |

« Réinitialiser » appelle `clearConsent()` pour rejouer le premier lancement.

## Firebase : où brancher `setConsent`

La démo **n'embarque pas Firebase** (pas de `google-services.json`, la CI doit
builder partout) : elle affiche le consent map produit par
`ConsentContract.toGoogleConsentMap(decision)`. Dans votre app, ce map se passe
à `FirebaseAnalytics.setConsent(...)` :

- **au démarrage**, avant tout `logEvent` — au premier lancement le map est
  entièrement `denied` (refus par défaut), donc aucun hit ne part ;
- **après chaque `setConsent()`** du SDK (le commentaire `applyGoogleConsent`
  dans `MainActivity.kt` donne le code exact, mapping
  `analytics → analytics_storage`, `marketing → ad_storage + ad_user_data +
  ad_personalization`).

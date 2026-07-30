# Release — flowconsent-mobile

Une release = **un tag git `vX.Y.Z`**, et rien d'autre. Le même tag pilote les
deux canaux :

- **Maven Central** : le workflow `release.yml` se déclenche sur le tag,
  builde, signe et uploade `com.flowconsent:flowconsent-core` et
  `com.flowconsent:flowconsent-android` en version `X.Y.Z` (le `v` est retiré
  par le build racine).
- **SPM (iOS)** : il n'y a **rien à publier** — SPM consomme le repo git
  directement, le tag `vX.Y.Z` *est* la release. Les consommateurs déclarent
  `.package(url: "https://github.com/BeBranded-xyz/flowconsent-mobile", exact: "X.Y.Z")`.
  Le repo est public : aucun accès git particulier n'est requis côté consommateur.

Conséquence : **la version Maven et la version SPM ne peuvent pas diverger** —
c'est le même tag. Ne jamais publier un canal sans l'autre ; c'est pour ça que
`release.yml` fait dépendre la publication Maven des tests Swift (`ios-tests`) :
un tag rouge côté iOS n'est publié nulle part.

## Prérequis une seule fois (à créer par Maxime)

Les 4 secrets GitHub lus par `release.yml`. Tant qu'ils n'existent pas, le
workflow échoue proprement au job `check-secrets` sans rien publier.

### 1. Compte Sonatype Central Portal + namespace `com.flowconsent`

1. Créer un compte sur <https://central.sonatype.com/> (email
   `max@flowconsent.com`).
2. Ajouter le namespace `com.flowconsent` (Publish → Namespaces → Add
   Namespace). Sonatype demande de prouver la propriété du domaine
   `flowconsent.com` : poser le **record DNS TXT** indiqué (une clé de
   vérification) sur la zone `flowconsent.com` (Cloudflare), puis lancer la
   vérification. C'est le même mécanisme que la vérification d'un domaine
   email.
3. Une fois le namespace vérifié : générer un **token de publication**
   (compte → View Account → Generate User Token). Il fournit un couple
   username/password :
   - `MAVEN_CENTRAL_USERNAME` = le username du token ;
   - `MAVEN_CENTRAL_PASSWORD` = le password du token.

### 2. Clé GPG de signature

Maven Central exige des artefacts signés (fichiers `.asc`).

```sh
# Générer la clé (RSA 4096, sans expiration ou 2 ans, au choix) :
gpg --full-generate-key
# Identité : BeBranded <max@flowconsent.com> ; choisir une passphrase et la garder.

# Récupérer l'ID de la clé :
gpg --list-secret-keys --keyid-format long
# → ligne `sec rsa4096/<KEY_ID>`

# Publier la clé PUBLIQUE (obligatoire, Central la vérifie) :
gpg --keyserver keyserver.ubuntu.com --send-keys <KEY_ID>

# Exporter la clé PRIVÉE en ASCII armoré (c'est la valeur du secret) :
gpg --armor --export-secret-keys <KEY_ID>
```

- `SIGNING_KEY` = la sortie complète de l'export armoré (bloc
  `-----BEGIN PGP PRIVATE KEY BLOCK-----` … `END`) ;
- `SIGNING_PASSWORD` = la passphrase de la clé.

Sauvegarder la clé privée et la passphrase dans le gestionnaire de mots de
passe — une clé perdue = nouvelle clé à republier, sans drame mais évitable.

### 3. Secrets GitHub

```sh
gh secret set MAVEN_CENTRAL_USERNAME -R BeBranded-xyz/flowconsent-mobile
gh secret set MAVEN_CENTRAL_PASSWORD -R BeBranded-xyz/flowconsent-mobile
gh secret set SIGNING_KEY -R BeBranded-xyz/flowconsent-mobile < signing-key.asc
gh secret set SIGNING_PASSWORD -R BeBranded-xyz/flowconsent-mobile
```

(Sans argument, `gh secret set` lit la valeur au prompt ; pour `SIGNING_KEY`,
passer par un fichier temporaire comme ci-dessus, puis le supprimer.)

## Publier une release

```sh
git tag v0.1.0
git push origin v0.1.0
```

Le workflow `release.yml` enchaîne : vérification des secrets → synchro des
fixtures (`scripts/check-fixtures-sync.sh`) → tests Swift (le tag est la
release SPM) → tests Kotlin + AAR → `publishAggregationToCentralPortal`.

La publication est en **`USER_MANAGED`** : l'upload atterrit sur
<https://central.sonatype.com/publishing> en attente de validation manuelle.
**Vérifier le contenu du dépôt puis cliquer Publish** pour le rendre public
(compter ensuite ~30 min de propagation vers Maven Central). Quand le
processus sera rodé, passer `publishingType` à `AUTOMATIC` dans
`settings.gradle.kts` pour supprimer cette étape.

Un tag ne se republie pas : si la release est ratée, corriger puis tagger la
version suivante (`v0.1.1`).

## Vérifier en local (sans rien publier)

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew publishToMavenLocal --console=plain
```

Publie dans `~/.m2/repository/com/flowconsent/…` en version `0.1.0-SNAPSHOT`
(aucun tag exact sur le commit → version de travail ; sur un commit taggé, la
version du tag est reprise). Sans `SIGNING_KEY` dans l'environnement, les
artefacts ne sont pas signés — c'est voulu, la signature n'est requise que
pour Maven Central.

## Fixtures du contrat v1 — synchro des copies vendorisées

`scripts/check-fixtures-sync.sh` (job `fixtures-sync` de la CI et de la
release) vérifie que les copies vendorisées de `contract-fixtures/v1.json`
(`core/src/test/resources/contract-fixtures/` et
`Tests/FlowConsentCoreTests/Resources/`) sont identiques octet pour octet,
et identiques au `contract-fixtures/v1.json` publié par le paquet npm
`@flowconsent/server-sdk`.

**Limite actuelle** : `@flowconsent/server-sdk` n'est pas encore publié sur
npm. Tant que c'est le cas, le script ignore la comparaison amont (notice
dans les logs) et ne compare que les copies internes entre elles ; la source
amont réelle reste
`flowapps/packages/flowconsent-server-sdk/contract-fixtures/v1.json` dans le
monorepo, à comparer à la main en cas de doute. Dès que le paquet sera
publié, la comparaison npm s'activera toute seule, sans modification.

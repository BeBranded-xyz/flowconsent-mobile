# Release — flowconsent-mobile

A release = **one git tag `vX.Y.Z`**, nothing else. The same tag drives both
channels:

- **Maven Central**: the `release.yml` workflow triggers on the tag, builds,
  signs and uploads `com.flowconsent:flowconsent-core` and
  `com.flowconsent:flowconsent-android` as version `X.Y.Z` (the `v` prefix is
  stripped by the root build).
- **SPM (iOS)**: there is **nothing to publish** — SPM consumes the git repo
  directly, the `vX.Y.Z` tag *is* the release. Consumers declare
  `.package(url: "https://github.com/BeBranded-xyz/flowconsent-mobile", exact: "X.Y.Z")`.
  The repo is public: no special git access is required on the consumer side.

Consequence: **the Maven version and the SPM version cannot diverge** — it is
the same tag. Never publish one channel without the other; that is why
`release.yml` makes the Maven publication depend on the Swift tests
(`ios-tests`): a tag that is red on iOS is published nowhere.

## One-time prerequisites (created by the maintainer)

The 4 GitHub secrets read by `release.yml`. As long as they do not exist, the
workflow fails cleanly at the `check-secrets` job without publishing anything.

### 1. Sonatype Central Portal account + `com.flowconsent` namespace

1. Create an account on <https://central.sonatype.com/>.
2. Add the `com.flowconsent` namespace (Publish → Namespaces → Add
   Namespace). Sonatype asks for proof of ownership of the
   `flowconsent.com` domain: set the requested **DNS TXT record** (a
   verification key) on the `flowconsent.com` zone (Cloudflare), then run the
   verification. Same mechanism as verifying an email domain.
3. Once the namespace is verified: generate a **publishing token**
   (account → View Account → Generate User Token). It yields a
   username/password pair:
   - `MAVEN_CENTRAL_USERNAME` = the token username;
   - `MAVEN_CENTRAL_PASSWORD` = the token password.

   Beware: the API only accepts a **generated user token** — the account
   password itself is rejected with `401 Invalid token`.

### 2. GPG signing key

Maven Central requires signed artifacts (`.asc` files).

```sh
# Generate the key (RSA 4096, no expiry or 2 years, your choice):
gpg --full-generate-key
# Identity: BeBranded <max@flowconsent.com>; pick a passphrase and keep it.

# Get the key ID:
gpg --list-secret-keys --keyid-format long
# → line `sec rsa4096/<KEY_ID>`

# Publish the PUBLIC key (mandatory, Central verifies it):
gpg --keyserver keyserver.ubuntu.com --send-keys <KEY_ID>

# Export the PRIVATE key as ASCII armor (this is the secret value):
gpg --armor --export-secret-keys <KEY_ID>
```

- `SIGNING_KEY` = the full armored export (block
  `-----BEGIN PGP PRIVATE KEY BLOCK-----` … `END`);
- `SIGNING_PASSWORD` = the key passphrase.

Back up the private key and the passphrase in the password manager — a lost
key = a new key to republish, no drama but avoidable.

### 3. GitHub secrets

```sh
gh secret set MAVEN_CENTRAL_USERNAME -R BeBranded-xyz/flowconsent-mobile
gh secret set MAVEN_CENTRAL_PASSWORD -R BeBranded-xyz/flowconsent-mobile
gh secret set SIGNING_KEY -R BeBranded-xyz/flowconsent-mobile < signing-key.asc
gh secret set SIGNING_PASSWORD -R BeBranded-xyz/flowconsent-mobile
```

(Without an argument, `gh secret set` prompts for the value; for
`SIGNING_KEY`, go through a temporary file as above, then delete it.)

## Publishing a release

```sh
git tag v0.1.0
git push origin v0.1.0
```

The `release.yml` workflow chains: secrets check → fixtures sync
(`scripts/check-fixtures-sync.sh`) → Swift tests (the tag is the SPM
release) → Kotlin tests + AAR → `publishAggregationToCentralPortal`.

Publishing is **`AUTOMATIC`**: once the upload passes Central Portal
validation, it is published without any manual action (allow ~30 min of
propagation to Maven Central). To reinstate a manual review step, switch
`publishingType` back to `USER_MANAGED` in `settings.gradle.kts` — the
upload then waits on <https://central.sonatype.com/publishing> for a manual
Publish click.

A tag is never re-published: if a release fails **before anything was
uploaded**, the tag may be moved to the fixed commit; after a successful
Maven upload, fix and tag the next version (`v0.1.1`).

## Verifying locally (without publishing anything)

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew publishToMavenLocal --console=plain
```

Publishes into `~/.m2/repository/com/flowconsent/…` as `0.1.0-SNAPSHOT`
(no exact tag on the current commit → working version; on a tagged commit,
the tag version is used). Without `SIGNING_KEY` in the environment, artifacts
are not signed — intentional, signing is only required for Maven Central.

## Contract v1 fixtures — keeping the vendored copies in sync

`scripts/check-fixtures-sync.sh` (the `fixtures-sync` job in CI and in the
release) checks that the vendored copies of `contract-fixtures/v1.json`
(`core/src/test/resources/contract-fixtures/` and
`Tests/FlowConsentCoreTests/Resources/`) are byte-for-byte identical, and
identical to the `contract-fixtures/v1.json` published by the npm package
`@flowconsent/server-sdk`.

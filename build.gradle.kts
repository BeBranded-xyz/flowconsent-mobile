// Version pilotée par le tag git : `vX.Y.Z` → `X.Y.Z`, la même pour Maven
// Central et SPM (le tag EST la release iOS). Ordre de résolution :
// 1. FLOWCONSENT_SDK_VERSION (posé par release.yml depuis le nom du tag) ;
// 2. tag exact sur le commit courant (`git describe --exact-match`) ;
// 3. sinon version de travail 0.1.0-SNAPSHOT (dev, publishToMavenLocal).
fun exactGitTag(): String? = try {
    val process = ProcessBuilder("git", "describe", "--tags", "--exact-match", "--match", "v*")
        .directory(rootDir)
        .redirectErrorStream(true)
        .start()
    val output = process.inputStream.bufferedReader().readText().trim()
    if (process.waitFor() == 0 && output.startsWith("v")) output else null
} catch (_: Exception) {
    null
}

val sdkVersion: String =
    (System.getenv("FLOWCONSENT_SDK_VERSION")?.takeIf { it.isNotBlank() } ?: exactGitTag())
        ?.removePrefix("v")
        ?: "0.1.0-SNAPSHOT"

// Le plugin nmcp résout com.gradleup.nmcp:nmcp-tasks dans le projet RACINE au
// moment de la publication (tâche nmcpCheckAggregationFiles) : sans repository
// ici, la release échoue alors que build et tests passent.
repositories {
    mavenCentral()
}

allprojects {
    // groupId Maven Central = namespace Sonatype `com.flowconsent`, vérifié
    // par DNS sur flowconsent.com (cf. RELEASING.md) — le domaine du PRODUIT,
    // comme @flowconsent/server-sdk côté npm et le module SPM FlowConsent.
    // Les packages Kotlin portent le même préfixe (com.flowconsent.*).
    group = "com.flowconsent"
    version = sdkVersion
}

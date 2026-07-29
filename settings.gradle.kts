pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    // Publication Maven Central via l'API du Sonatype Central Portal : agrège
    // les publications de :core et :android en un seul dépôt. Déclenché par
    // release.yml (tâche publishAggregationToCentralPortal), cf. RELEASING.md.
    id("com.gradleup.nmcp.settings") version "1.6.1"
}

nmcpSettings {
    centralPortal {
        // System.getenv (valeurs simples) et non providers.environmentVariable :
        // le plugin settings isole son action de cycle de vie et ne sait pas
        // sérialiser un Provider. Variables absentes en local = pas de
        // publication possible, c'est le workflow release.yml qui les fournit.
        System.getenv("MAVEN_CENTRAL_USERNAME")?.let { username = it }
        System.getenv("MAVEN_CENTRAL_PASSWORD")?.let { password = it }
        // USER_MANAGED : le dépôt uploadé attend une validation manuelle sur
        // central.sonatype.com avant d'être rendu public — garde-fou voulu
        // pour les premières releases. Passer à AUTOMATIC quand le processus
        // sera rodé.
        publishingType = "USER_MANAGED"
    }
}

rootProject.name = "flowconsent-mobile"

// :core est volontairement un module Kotlin/JVM pur, sans dépendance Android :
// c'est le moteur du contrat v1, testé contre les fixtures partagées avec le
// server-sdk. Le module :android (à venir, phase 1b) n'ajoutera que le
// stockage (SharedPreferences), la preuve (/track) et la config distante.
include(":core")
include(":android")
// App démo Compose (cadrage §4 point 5) : écran d'exemple copiable, jamais
// publié — il consomme :android comme le ferait une app cliente.
include(":demo-android")

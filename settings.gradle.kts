pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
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

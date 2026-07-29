// App démo Compose : l'écran de recueil « copiable, pas packagé » du cadrage
// (§4 point 5). Elle consomme la façade :android exactement comme le ferait
// une app cliente — rien ici n'est publié.
plugins {
    id("com.android.application") version "8.13.0"
    kotlin("android") version "2.2.0"
    id("org.jetbrains.kotlin.plugin.compose") version "2.2.0"
}

android {
    namespace = "xyz.bebranded.flowconsent.demo"
    compileSdk = 35
    defaultConfig {
        applicationId = "xyz.bebranded.flowconsent.demo"
        minSdk = 24
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"
    }
    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

repositories {
    google()
    mavenCentral()
}

dependencies {
    implementation(project(":android"))

    implementation(platform("androidx.compose:compose-bom:2024.09.03"))
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")

    // PAS de dépendance Firebase : la CI n'a pas de google-services.json, et
    // la démo doit builder partout. Le point de branchement
    // FirebaseAnalytics.setConsent(...) est documenté dans MainActivity.kt
    // (applyGoogleConsent) et dans le README du module.
}

plugins {
    id("com.android.library") version "8.13.0"
    kotlin("android") version "2.2.0"
}

android {
    namespace = "xyz.bebranded.flowconsent.android"
    compileSdk = 35
    defaultConfig { minSdk = 24 }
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
    // org.json vient de la plateforme Android : :core reste sans dépendance.
    api(project(":core"))
}

// Écran de consentement Compose prêt à l'emploi (v0.3). Module à part pour
// que :android reste sans Compose : une app en Views n'embarque rien de plus.
plugins {
    id("com.android.library") version "8.13.0"
    kotlin("android") version "2.2.0"
    id("org.jetbrains.kotlin.plugin.compose") version "2.2.0"
    `maven-publish`
    signing
}

// group et version viennent du build racine (version pilotée par le tag git).

android {
    namespace = "com.flowconsent.compose"
    compileSdk = 35
    defaultConfig { minSdk = 24 }
    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    publishing {
        singleVariant("release") {
            withSourcesJar()
            withJavadocJar()
        }
    }
}

repositories {
    google()
    mavenCentral()
}

dependencies {
    api(project(":android"))
    implementation(platform("androidx.compose:compose-bom:2024.09.03"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
}

// components["release"] n'existe qu'une fois le plugin Android évalué.
// La dépendance vers :core est résolue par Gradle avec les coordonnées de la
// publication de :core (com.flowconsent:flowconsent-core), pas le nom du module.
afterEvaluate {
    publishing {
        publications {
            create<MavenPublication>("release") {
                artifactId = "flowconsent-android-compose"
                from(components["release"])
                pom {
                    name = "FlowConsent Android Compose"
                    description = "Écran de consentement Compose prêt à l'emploi pour le SDK " +
                        "Android FlowConsent."
                    url = "https://github.com/BeBranded-xyz/flowconsent-mobile"
                    licenses {
                        license {
                            name = "MIT License"
                            url = "https://opensource.org/license/mit"
                        }
                    }
                    developers {
                        developer {
                            id = "bebranded"
                            name = "BeBranded"
                            email = "max@bebranded.xyz"
                            organization = "BeBranded"
                            organizationUrl = "https://flowconsent.com"
                        }
                    }
                    scm {
                        connection = "scm:git:https://github.com/BeBranded-xyz/flowconsent-mobile.git"
                        developerConnection = "scm:git:ssh://git@github.com/BeBranded-xyz/flowconsent-mobile.git"
                        url = "https://github.com/BeBranded-xyz/flowconsent-mobile"
                    }
                }
            }
        }
    }

    signing {
        // Signature exigée par Maven Central ; absente en local, cf. :core.
        val signingKey = System.getenv("SIGNING_KEY")
        val signingPassword = System.getenv("SIGNING_PASSWORD")
        if (!signingKey.isNullOrBlank()) {
            useInMemoryPgpKeys(signingKey, signingPassword)
            sign(publishing.publications)
        }
    }
}

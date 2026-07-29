plugins {
    id("com.android.library") version "8.13.0"
    kotlin("android") version "2.2.0"
    `maven-publish`
    signing
}

// group et version viennent du build racine (version pilotée par le tag git).

android {
    namespace = "xyz.bebranded.flowconsent.android"
    compileSdk = 35
    defaultConfig { minSdk = 24 }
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
    // org.json vient de la plateforme Android : :core reste sans dépendance.
    api(project(":core"))
}

// components["release"] n'existe qu'une fois le plugin Android évalué.
// La dépendance vers :core est résolue par Gradle avec les coordonnées de la
// publication de :core (xyz.bebranded:flowconsent-core), pas le nom du module.
afterEvaluate {
    publishing {
        publications {
            create<MavenPublication>("release") {
                artifactId = "flowconsent-android"
                from(components["release"])
                pom {
                    name = "FlowConsent Android"
                    description = "SDK Android FlowConsent : stockage local du consentement " +
                        "(contrat v1), preuve POST /track, config distante GET /config."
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
                            organizationUrl = "https://bebranded.xyz"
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

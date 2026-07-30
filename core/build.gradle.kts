plugins {
    kotlin("jvm") version "2.2.0"
    `maven-publish`
    signing
}

// group et version viennent du build racine (version pilotée par le tag git).

repositories {
    mavenCentral()
}

dependencies {
    // org.json : présent nativement sur Android — dépendance JVM uniquement,
    // le module Android l'exclura. Le cœur reste sans dépendance embarquée.
    compileOnly("org.json:json:20250107")
    testImplementation("org.json:json:20250107")
    testImplementation(kotlin("test"))
}

kotlin {
    jvmToolchain(21)
}

java {
    withSourcesJar()
    withJavadocJar()
}

tasks.test {
    useJUnitPlatform()
}

publishing {
    publications {
        create<MavenPublication>("maven") {
            artifactId = "flowconsent-core"
            from(components["java"])
            pom {
                name = "FlowConsent Core"
                description = "Moteur du contrat de consentement FlowConsent v1 " +
                    "(Kotlin/JVM, refus par défaut, fixtures partagées avec @flowconsent/server-sdk)."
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
    // Signature exigée par Maven Central. En local (publishToMavenLocal) les
    // variables sont absentes : on ne signe pas, et c'est voulu.
    val signingKey = System.getenv("SIGNING_KEY")
    val signingPassword = System.getenv("SIGNING_PASSWORD")
    if (!signingKey.isNullOrBlank()) {
        useInMemoryPgpKeys(signingKey, signingPassword)
        sign(publishing.publications)
    }
}

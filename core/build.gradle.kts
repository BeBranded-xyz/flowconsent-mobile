plugins {
    kotlin("jvm") version "2.2.0"
}

group = "xyz.bebranded.flowconsent"
version = "0.1.0"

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

tasks.test {
    useJUnitPlatform()
}

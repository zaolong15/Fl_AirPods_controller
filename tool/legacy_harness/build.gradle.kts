import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("jvm") version "2.0.21"
    application
}

group = "app.podsbridge"
version = "0.1.0"

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("com.google.code.gson:gson:2.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.8.1")
}

// Copies the selected legacy sources into the build directory before compiling.
// The legacy tree itself is never modified.
val legacyRoot = rootProject.layout.projectDirectory.dir("../../legacy/app/src/main/java")

val syncLegacySources = tasks.register<Sync>("syncLegacySources") {
    from(legacyRoot) {
        include(
            "app/podsbridge/Prefs.kt",
            "app/podsbridge/aap/Proto.kt",
            "app/podsbridge/aap/HeadCodec.kt",
            "app/podsbridge/aap/Aap.kt",
            "app/podsbridge/aap/AapCtl.kt",
            "app/podsbridge/aap/Transport.kt",
            "app/podsbridge/PodsStore.kt",
            "app/podsbridge/Gestures.kt",
            "app/podsbridge/audio/Effects.kt",
            "app/podsbridge/ble/BleBattery.kt",
            "app/podsbridge/media/MediaStore.kt",
        )
    }
    into(layout.buildDirectory.dir("legacy-src"))
}

kotlin.sourceSets.named("main") {
    kotlin.srcDir(layout.buildDirectory.dir("legacy-src"))
}

tasks.named("compileKotlin") {
    dependsOn(syncLegacySources)
}

application {
    mainClass.set("app.podsbridge.harness.MainKt")
}

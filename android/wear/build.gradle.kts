import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

abstract class WatchQuranAssets : DefaultTask() {
    @get:InputDirectory
    abstract val source: DirectoryProperty

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @TaskAction
    fun copyAssets() {
        val from = source.get().asFile
        val to = output.get().asFile
        for (name in listOf("quran.json", "LICENSE.txt")) {
            from.resolve(name).copyTo(to.resolve(name), overwrite = true)
        }
    }
}

val watchQuranAssets = tasks.register<WatchQuranAssets>("generateWatchQuranAssets") {
    source.set(rootProject.layout.projectDirectory.dir("../assets/quran"))
}

androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(watchQuranAssets, WatchQuranAssets::output)
    }
}

android {

    namespace = "app.sakina.app"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        // the same id as the phone app: Google Play pairs them, and the Data Layer only talks to the same id + key
        applicationId = "app.sakina.app"
        minSdk = 30 // Wear OS 3: Galaxy Watch4 and newer, Pixel Watch, every current Wear OS watch
        targetSdk = 35 // Google Play: Wear OS apps target Android 15 (API 35) from 31 Aug 2026
        versionCode = 100033
        versionName = "1.1.3"
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    val sharedKey = rootProject.file("../keys/sakina-debug.keystore")
    signingConfigs {
        if (sharedKey.exists()) {
            create("sakina") {
                storeFile = sharedKey
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }
    // -Pplay: sign with Google Play's upload key (keys/key.properties) for the Play bundle
    val playProps = Properties().apply {
        val f = rootProject.file("../keys/key.properties")
        if (f.exists()) f.inputStream().use { load(it) }
    }
    val playRequested = project.hasProperty("play")
    val forPlay = playRequested && playProps.getProperty("storeFile") != null
    buildFeatures { buildConfig = true }
    defaultConfig { buildConfigField("boolean", "GITHUB_UPDATES", (!playRequested).toString()) }
    if (forPlay) {
        signingConfigs.create("upload") {
            storeFile = rootProject.file(playProps.getProperty("storeFile"))
            storePassword = playProps.getProperty("storePassword")
            keyAlias = playProps.getProperty("keyAlias")
            keyPassword = playProps.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            signingConfig = if (forPlay) signingConfigs.getByName("upload") else if (sharedKey.exists()) signingConfigs.getByName("sakina") else signingConfigs.getByName("debug")
            // R8 shrinks the watch app (Compose + fonts) to a few MB
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        debug {
            if (sharedKey.exists()) signingConfig = signingConfigs.getByName("sakina")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true }
}

kotlin {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
}

// the prayer library is Java 21 bytecode: run unit tests on JDK 21 when it's on this machine
tasks.withType<Test>().configureEach {
    val jdk21 = file(System.getProperty("user.home") + "/Development/jdk21/Contents/Home/bin/java")
    if (jdk21.exists()) executable = jdk21.path
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.11.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.core:core-ktx:1.19.1")
    implementation("androidx.wear.compose:compose-material3:1.7.2")
    implementation("androidx.wear.compose:compose-foundation:1.7.2")
    implementation("androidx.wear.tiles:tiles:1.6.2")
    implementation("androidx.wear.protolayout:protolayout:1.4.2")
    implementation("androidx.wear.protolayout:protolayout-expression:1.4.2")
    implementation("androidx.wear.watchface:watchface-complications-data-source-ktx:1.3.0")
    implementation("com.google.android.gms:play-services-wearable:20.0.1")
    // standalone: one location fix (the watch's own, or the phone's through the watch)
    implementation("com.google.android.gms:play-services-location:21.2.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.11.0")
    implementation("com.google.guava:guava:33.4.8-android")
    // same prayer-time algorithms as the phone's Dart `adhan` package
    implementation("com.batoulapps.adhan:adhan2:0.0.7")
    testImplementation("junit:junit:4.13.2")
}

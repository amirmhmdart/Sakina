import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    // Lint's release check crashes on this toolchain (a detector error, not a code issue); skip it.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    namespace = "app.sakina.app"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications needs java.time on older Android
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "app.sakina.app"
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The owner's test key (keys/sakina-debug.keystore, kept out of git) signed Sakina 0.9; using it keeps updates
    // installable over each other on any machine. Falls back to the local debug key if it's absent.
    val sharedKey = rootProject.file("../keys/sakina-debug.keystore")
    signingConfigs {
        if (sharedKey.exists()) {
            create("sakina") {
                storeFile = sharedKey
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
                // every signature scheme, so old and new Android versions (and OEM installers) all accept it
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    // Google Play's upload key (keys/key.properties + keys/sakina-upload.jks, private, never in git)
    val playProps = Properties().apply {
        val f = rootProject.file("../keys/key.properties")
        if (f.exists()) f.inputStream().use { load(it) }
    }
    if (playProps.getProperty("storeFile") != null) {
        signingConfigs.create("upload") {
            storeFile = rootProject.file(playProps.getProperty("storeFile"))
            storePassword = playProps.getProperty("storePassword")
            keyAlias = playProps.getProperty("keyAlias")
            keyPassword = playProps.getProperty("keyPassword")
        }
    }

    // two builds of the same app: «github» (APK files, in-app updates) and «play» (Google Play's own
    // updates; no self-update and no install permission, as Play requires)
    flavorDimensions += "store"
    productFlavors {
        create("github") {
            dimension = "store"
            signingConfig = if (sharedKey.exists()) signingConfigs.getByName("sakina") else signingConfigs.getByName("debug")
        }
        create("play") {
            dimension = "store"
            signingConfig = if (playProps.getProperty("storeFile") != null) signingConfigs.getByName("upload") else signingConfigs.getByName("debug")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // phone ⇄ watch (Wearable Data Layer)
    implementation("com.google.android.gms:play-services-wearable:20.0.1")
}

flutter {
    source = "../.."
}

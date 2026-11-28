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
            }
        }
    }

    buildTypes {
        release {
            // Test builds are signed with the shared debug key so they install straight from the file.
            signingConfig = if (sharedKey.exists()) signingConfigs.getByName("sakina") else signingConfigs.getByName("debug")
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

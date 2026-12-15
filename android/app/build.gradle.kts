import java.util.Base64

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val noxEmulatorMode = providers.gradleProperty("dart-defines").orNull
    ?.split(",")?.any {
        String(Base64.getDecoder().decode(it), Charsets.UTF_8) ==
            "NOX_USE_EMULATORS=true"
    } == true

if (noxEmulatorMode) {
    if (gradle.startParameter.taskNames.any {
            it.contains("release", ignoreCase = true) ||
                it.contains("profile", ignoreCase = true)
        }) {
        throw GradleException("NOX_USE_EMULATORS requires a debug Android build")
    }
    tasks.withType<com.google.gms.googleservices.GoogleServicesTask>().configureEach {
        if (name == "processDebugGoogleServices") {
            (googleServicesJsonFiles as org.gradle.api.file.ConfigurableFileCollection)
                .setFrom(file("src/emulator/google-services.json"))
        }
    }
}

android {
    namespace = "com.nox.nox"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.nox.nox"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            if (noxEmulatorMode) applicationIdSuffix = ".emulator"
        }
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    if (noxEmulatorMode) {
        sourceSets.getByName("debug") {
            manifest.srcFile("src/emulator/AndroidManifest.xml")
            res.srcDir("src/emulator/res")
        }
    }
}

flutter {
    source = "../.."
}

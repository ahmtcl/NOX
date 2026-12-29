import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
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
    // After the plugin has set its own choice, which would otherwise win.
    afterEvaluate {
        tasks.named<com.google.gms.googleservices.GoogleServicesTask>("processDebugGoogleServices") {
            googleServicesJsonFiles.set(listOf(file("src/emulator/google-services.json")))
        }
    }
}

// Kept out of git. Create android/key.properties to sign store builds.
val releaseKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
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

    signingConfigs {
        if (releaseKey.getProperty("storeFile") != null) {
            create("release") {
                storeFile = rootProject.file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            if (noxEmulatorMode) applicationIdSuffix = ".emulator"
        }
        release {
            // Without key.properties this falls back to the debug key, which the
            // Play Store rejects.
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
            // Only a store build sends its mapping file to Firebase.
            configure<com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension> {
                mappingFileUploadEnabled = releaseKey.getProperty("storeFile") != null
            }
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

import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is read from android/key.properties (git-ignored).
// See android/key.properties.example.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    // TODO(brand): set the final application ID before the first Play upload.
    // It can never change once the app is published.
    namespace = "com.devnestlab.tilly"
    // flutter_local_notifications and androidx.core 1.19 compile against
    // API 37. Only the compile SDK moves; targetSdk stays Flutter's default.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Needed by flutter_local_notifications for scheduled reminders.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.devnestlab.tilly"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Test builds only (GitHub Actions APKs for phones): a fixed,
        // public key so each new test APK installs over the last one and
        // keeps its data. Never used for Google Play.
        create("test") {
            keyAlias = "tillytest"
            keyPassword = "tillytest"
            storeFile = file("tilly-test.keystore")
            storePassword = "tillytest"
        }
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Falls back to the test key so `flutter run --release` works
            // locally and test APKs update in place. Play uploads must use
            // the release keystore (android/key.properties).
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("test")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // For the AppCompat launch theme the biometric prompt needs.
    implementation("androidx.appcompat:appcompat:1.7.1")
    // Reads the invite in a Play install link (referrer=invite%3D<token>).
    implementation("com.android.installreferrer:installreferrer:2.2")
}

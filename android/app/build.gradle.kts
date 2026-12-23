import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The selected app's ID, written by tool/select_app.dart.
val appProperties = Properties().apply {
    val file = rootProject.file("app.properties")
    if (!file.exists()) {
        throw GradleException("No android/app.properties: run `dart run tool/select_app.dart <app>` first.")
    }
    file.inputStream().use { load(it) }
}
val appId: String = appProperties.getProperty("appId")
// Zulip web logins come back to this scheme: `zulip`.
val loginScheme: String = appProperties.getProperty("loginScheme") ?: "zulip"

android {
    namespace = "com.zulip.flutter"
    // flutter_local_notifications and androidx.core need API 37 to compile against.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses java.time on older Androids.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = appId
        // Zulip's web logins come back to <loginScheme>://...
        manifestPlaceholders["loginScheme"] = loginScheme
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // FileProvider, to put an image on the clipboard.
    implementation("androidx.core:core-ktx:1.13.1")
}

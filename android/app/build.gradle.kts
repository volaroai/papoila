plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key that every published copy is signed with. It lives outside this
// folder, and tool/release.sh hands it over. See docs/release.md.
val releaseKey = providers.environmentVariable("PAPOILA_KEYSTORE")

android {
    namespace = "app.babymonitor.night_test"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent: with another ID it is another app. See docs/release.md.
        applicationId = "ai.volaro.papoila"
        // Only system versions released in the last two years: Android 16.
        // Older test phones: flutter build apk -P testMinSdk=29
        minSdk = (findProperty("testMinSdk") as String?)?.toInt() ?: 36
        // 37 adds a local network permission, which phase 1 has to request.
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    packaging {
        // Compressed in the APK and unpacked at install. That keeps
        // the download small.
        jniLibs.useLegacyPackaging = true
    }

    if (releaseKey.isPresent) {
        signingConfigs.create("published") {
            val password = providers.environmentVariable("PAPOILA_KEYSTORE_PASSWORD").get()
            storeFile = file(releaseKey.get())
            storePassword = password
            keyAlias = "papoila"
            keyPassword = password
        }
    }

    buildTypes {
        release {
            // Everybody else gets the debug key of their own computer, which
            // is enough to try the app and can't update a published copy.
            signingConfig =
                signingConfigs.getByName(if (releaseKey.isPresent) "published" else "debug")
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
    // Runs the cry detection model inside the app. Needs no Google services.
    implementation("com.google.ai.edge.litert:litert:2.5.0")
    // Only the names of what flutter_webrtc already brings along.
    compileOnly("io.github.webrtc-sdk:android:150.7871.10")
    testImplementation("junit:junit:4.13.2")
    // No versions: they must match what Flutter's integration_test brings along.
    androidTestImplementation("junit:junit")
    androidTestImplementation("androidx.test:runner")
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.learivo"
    // The notifications plugin needs Android 37 APIs to compile; this does not change which phones can install it.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by the notifications plugin (scheduled alerts).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.learivo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        multiDexEnabled = true
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Fixed key for TEST builds only (not secret), so each new test APK installs over the last one.
    // The real release key will live in GitHub Secrets, never in the repo.
    signingConfigs {
        getByName("debug") {
            storeFile = file("learivo-test.jks")
            storePassword = "learivotest"
            keyAlias = "learivotest"
            keyPassword = "learivotest"
        }
    }

    // The real upload key only exists in the release workflow (from GitHub Secrets). It is never in the repo.
    val releaseKeystore = System.getenv("LEARIVO_KEYSTORE_FILE")
    if (releaseKeystore != null) {
        signingConfigs {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = System.getenv("LEARIVO_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("LEARIVO_KEY_ALIAS")
                keyPassword = System.getenv("LEARIVO_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Without the secrets this is a test-signed build, and the release workflow refuses to publish it.
            signingConfig = signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Runs the background sync on a timer the phone manages.
    implementation("androidx.work:work-runtime:2.9.1")
}

flutter {
    source = "../.."
}

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.smart_student_ai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.smart_student_ai"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // flutter_secure_storage requires API 23 (Android Keystore AES-GCM).
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // Sign with the stable release keystore so every build shares one
            // Android signature and in-app updates can install over the
            // current app (data and login are preserved). Falls back to the
            // debug key when the release keystore is not configured, so local
            // / CI debug builds keep working.
            val storePass: String? = System.getenv("RELEASE_KEYSTORE_PASSWORD")
            val keyPass: String? = System.getenv("RELEASE_KEY_PASSWORD")
            val alias: String? = System.getenv("RELEASE_KEY_ALIAS")
            if (storePass != null && keyPass != null && alias != null) {
                signingConfig = signingConfigs.create("release") {
                    storeFile = rootProject.file("app/upload-keystore.jks")
                    storePassword = storePass
                    keyAlias = alias
                    keyPassword = keyPass
                    // Sign with every scheme: v1 (JAR) keeps older/OEM package
                    // installers happy, v2 is required on Android 7+, and v3
                    // covers key rotation. Some devices reject a v2-only APK
                    // with "package appears to be invalid".
                    enableV1Signing = true
                    enableV2Signing = true
                    enableV3Signing = true
                }
            } else {
                signingConfig = signingConfigs.getByName("debug")
            }
            // Keep the download small: strip unused Java/Kotlin code and resources.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // FileProvider used by the in-app updater to hand the APK to the installer.
    implementation("androidx.core:core-ktx:1.13.1")
}

flutter {
    source = "../.."
}

import java.util.Properties
import java.io.FileInputStream
import com.android.build.api.dsl.ApplicationExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

configure<ApplicationExtension> {
    namespace = "co.altme.alt.me.altme"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_1_8
        targetCompatibility = JavaVersion.VERSION_1_8
    }

    defaultConfig {
        // TODO(hawkbee): Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "co.altme.alt.me.altme"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(26, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    
    signingConfigs {
            create("release") {
              keyAlias = keystoreProperties["keyAlias"] as String
              keyPassword = keystoreProperties["keyPassword"] as String
              storeFile = keystoreProperties["storeFile"]?.let { file(it) }
              storePassword = keystoreProperties["storePassword"] as String
            }
    }
    buildFeatures {
        // AGP 9 disables resValue by default; the flavors set app_name through it.
        resValues = true
    }
    flavorDimensions += "default"
    productFlavors { 
        create("production") {
            dimension = "default"
            applicationIdSuffix = ""
            resValue(
              type = "string",
              name = "app_name",
              value = "Altme")
        }
        create("staging") {
            dimension = "default"
            applicationIdSuffix = ".stg"
            resValue(
              type = "string",
              name = "app_name",
              value = "[STG] Altme")
        }        
        create("development") {
            dimension = "default"
            applicationIdSuffix = ".dev"
            resValue(
              type = "string",
              name = "app_name",
              value = "[DEV] Altme")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            // Clear the automatically set filters.
            ndk.abiFilters.clear()
            // Set your custom filters.
            ndk.abiFilters.addAll(listOf("arm64-v8a", "armeabi-v7a"))
        }
        debug {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_1_8)
    }
}

configurations.all {
    resolutionStrategy {
        // beacon-android-sdk pulls com.goterl:lazysodium-android:5.0.2, whose
        // x86/x86_64/armeabi-v7a libsodium.so are built with 4 KB page alignment and
        // trip Play's "Does not support 16 KB" check. 5.2.0 ships 16 KB-aligned
        // (p_align 0x4000) libs for every ABI and drops the obsolete armeabi one.
        force("com.goterl:lazysodium-android:5.2.0")
    }
}

flutter {
    source = "../.."
}

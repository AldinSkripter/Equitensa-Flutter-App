import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadFile = file(System.getenv("EQUITENSA_SIGNING_PROPERTIES")
    ?: "${System.getProperty("user.home")}/.android/equitensa/key.properties")
val upload = Properties().apply {
    if (uploadFile.isFile) uploadFile.inputStream().use { load(it) }
}

android {
    namespace = "eu.equitensa.equitensa"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "eu.equitensa.equitensa"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("upload") {
            storeFile = uploadFile.parentFile.resolve(upload.getProperty("storeFile", "upload.p12"))
            keyAlias = upload.getProperty("keyAlias", "equitensa")
            storePassword = upload.getProperty("storePassword")
            keyPassword = upload.getProperty("keyPassword", storePassword)
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("upload")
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

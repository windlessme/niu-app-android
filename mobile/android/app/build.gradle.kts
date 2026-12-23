import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase (Google Analytics) config lives outside the repo too. Override the
// location with NIULIFE_GOOGLE_SERVICES; without it the app builds with
// analytics off.
val googleServicesFile = file(
    System.getenv("NIULIFE_GOOGLE_SERVICES")
        ?: "${System.getProperty("user.home")}/.config/niulife-firebase/google-services.json"
)
if (googleServicesFile.exists()) {
    googleServicesFile.copyTo(file("google-services.json"), overwrite = true)
    apply(plugin = "com.google.gms.google-services")
}

// Upload-key signing lives outside the repo. Override the location with
// NIULIFE_KEY_PROPERTIES. Without it a release APK falls back to debug signing
// for local testing, but a Play bundle refuses to build (see below).
val keyPropertiesFile = file(
    System.getenv("NIULIFE_KEY_PROPERTIES")
        ?: "${System.getProperty("user.home")}/.config/niulife-signing/key.properties"
)
val keyProperties = Properties().apply {
    if (keyPropertiesFile.exists()) keyPropertiesFile.inputStream().use { load(it) }
}

android {
    namespace = "me.windless.niulife"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The permanent Google Play package name.
        applicationId = "me.windless.niulife"
        minSdk = 26
        targetSdk = 36
        // From pubspec.yaml's version.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyPropertiesFile.exists()) {
            create("upload") {
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload")
                ?: signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// A Play upload signed with the debug key would be rejected, or worse, look
// fine until upload; fail the bundle instead of falling back.
tasks.matching { it.name == "bundleRelease" }.configureEach {
    doFirst {
        check(keyPropertiesFile.exists()) {
            "Upload key not found at $keyPropertiesFile; set NIULIFE_KEY_PROPERTIES"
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
    implementation("androidx.core:core:1.17.0")
    // JVM tests of the pure timetable logic (no device); org.json is a stub
    // in android.jar, so tests use the real one.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}

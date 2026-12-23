import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (gitignored) names the upload key.
// The upload keys live in .claude\vault\ and are never committed. Without the
// file a release build FAILS, unless it is asked for on purpose with
// -PallowDebugSigning=true (Gradle) or ZINWE_ALLOW_DEBUG_SIGNING=true (env, for
// flutter build, e.g. tools\check.ps1 -Release); such a build is debug-signed, can't be
// uploaded to Play and must never go to testers (review a1a #8). The build
// log always says which key signed a release.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
val hasUploadKey = keystorePropertiesFile.exists()
// `flutter build` does not pass ORG_GRADLE_PROJECT_* on, so the env var
// ZINWE_ALLOW_DEBUG_SIGNING=true is the way to ask from a flutter command.
val allowDebugSigning = (findProperty("allowDebugSigning") as String?)?.toBoolean() == true ||
    System.getenv("ZINWE_ALLOW_DEBUG_SIGNING")?.toBoolean() == true

android {
    namespace = "io.zinwe.business"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Fixed by the owner (DECISIONS D8a). Never change.
        applicationId = "io.zinwe.business"
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appLabel"] = "Zinwe Business Dev"
        }
        create("prod") {
            dimension = "env"
            manifestPlaceholders["appLabel"] = "Zinwe Business"
        }
    }

    signingConfigs {
        if (hasUploadKey) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "release" else "debug")
        }
    }
}

// Fail fast, before anything compiles, when a release would be signed with
// the debug key by accident.
gradle.taskGraph.whenReady {
    val release = allTasks.any { task ->
        task.project == project && task.name.contains("Release") &&
            (task.name.startsWith("assemble") || task.name.startsWith("bundle") ||
                task.name.startsWith("package") || task.name.startsWith("sign"))
    }
    if (release) {
        if (!hasUploadKey && !allowDebugSigning) {
            throw GradleException(
                "Release build without android/key.properties: it would be signed with the " +
                    "debug key. Add key.properties (upload key from the vault), or pass " +
                    "-PallowDebugSigning=true (env ZINWE_ALLOW_DEBUG_SIGNING=true with flutter build) " +
                    "for a local-only build that never goes to testers.",
            )
        }
        logger.lifecycle(
            if (hasUploadKey) "Release signing: upload key (key.properties)"
            else "Release signing: DEBUG key (allowDebugSigning). Local only: not for Play or testers.",
        )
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
    // Theme.AppCompat for LaunchTheme / NormalTheme (res/values*/styles.xml):
    // local_auth's BiometricPrompt needs an AppCompat theme on Android 8.1
    // and below.
    implementation("androidx.appcompat:appcompat:1.6.1")
}

// Firebase: apply google-services only when a flavour has its config file
// (android/app/src/<flavour>/google-services.json, copied from the vault by
// tools/copy-firebase.ps1). Builds work without it; a flavour without the file
// only gets a warning, not a failure.
val firebaseFlavours = listOf("dev", "prod").filter { file("src/$it/google-services.json").exists() }
if (firebaseFlavours.isNotEmpty()) {
    apply(plugin = "com.google.gms.google-services")
    extensions.configure<com.google.gms.googleservices.GoogleServicesPlugin.GoogleServicesPluginConfig> {
        missingGoogleServicesStrategy =
            com.google.gms.googleservices.GoogleServicesPlugin.MissingGoogleServicesStrategy.WARN
    }
    logger.lifecycle("google-services applied for: ${firebaseFlavours.joinToString()}")
}

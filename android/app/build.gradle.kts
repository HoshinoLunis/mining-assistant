import java.io.File
import java.security.KeyStore
import java.security.cert.X509Certificate

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningVariables = listOf(
    "MINING_RELEASE_STORE_FILE",
    "MINING_RELEASE_STORE_PASSWORD",
    "MINING_RELEASE_KEY_ALIAS",
    "MINING_RELEASE_KEY_PASSWORD",
)
val releaseSigning = releaseSigningVariables.associateWith {
    providers.environmentVariable(it).orNull?.takeIf { value -> value.isNotBlank() }
}
val releaseKeystore = releaseSigning.getValue("MINING_RELEASE_STORE_FILE")?.let(::File)
val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        val missing = releaseSigning.filterValues { it == null }.keys
        check(missing.isEmpty()) {
            "Release signing requires the environment variables: ${missing.joinToString()}. " +
                "Supply the production signing keystore or build the debug variant for local testing."
        }
        check(releaseKeystore != null && releaseKeystore.isAbsolute && releaseKeystore.isFile) {
            "MINING_RELEASE_STORE_FILE must point to an existing keystore by absolute path."
        }
        val alias = releaseSigning.getValue("MINING_RELEASE_KEY_ALIAS")!!
        check(!alias.equals("androiddebugkey", ignoreCase = true) &&
            !releaseKeystore.name.equals("debug.keystore", ignoreCase = true)) {
            "An Android debug keystore cannot sign the release variant."
        }
        val certificate = try {
            val store = KeyStore.getInstance(
                releaseKeystore,
                releaseSigning.getValue("MINING_RELEASE_STORE_PASSWORD")!!.toCharArray(),
            )
            val key = store.getKey(alias, releaseSigning.getValue("MINING_RELEASE_KEY_PASSWORD")!!.toCharArray())
            if (key is java.security.PrivateKey) store.getCertificate(alias) as? X509Certificate else null
        } catch (_: Exception) {
            null
        }
        check(certificate != null) {
            "Cannot read the release private key. Check the keystore format, alias and credentials."
        }
        check(!certificate.subjectX500Principal.name.contains("CN=Android Debug", ignoreCase = true)) {
            "An Android debug certificate cannot sign the release variant."
        }
    }
}

android {
    namespace = "dev.mineraltools.mining_assistant"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.mineraltools.mining_assistant"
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

    signingConfigs {
        create("miningRelease") {
            storeFile = releaseKeystore
            storePassword = releaseSigning.getValue("MINING_RELEASE_STORE_PASSWORD")
            keyAlias = releaseSigning.getValue("MINING_RELEASE_KEY_ALIAS")
            keyPassword = releaseSigning.getValue("MINING_RELEASE_KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("miningRelease")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" || it.name == "validateSigningRelease" }.configureEach {
    dependsOn(verifyReleaseSigning)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

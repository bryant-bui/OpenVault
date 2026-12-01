import com.android.build.api.variant.FilterConfiguration
import com.android.build.api.variant.impl.VariantOutputImpl
import java.io.FileInputStream
import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

val localProps = Properties().apply {
    val propsFile = rootProject.file("local.properties")
    if (propsFile.exists()) {
        propsFile.inputStream().use { load(it) }
    }
}
val rawDefaultServerUrl = localProps.getProperty("OPENVAULT_SERVER_URL")
    ?.trim()
    ?.takeIf { it.isNotEmpty() }
    ?: "https://your-openvault-api.workers.dev"
val escapedDefaultServerUrl = rawDefaultServerUrl
    .replace("\\", "\\\\")
    .replace("\"", "\\\"")

val keystorePropertiesFile = rootProject.file("keystore.properties")
val keystoreProperties = Properties()
val hasReleaseSigning = if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    !keystoreProperties.getProperty("storeFile").isNullOrBlank() &&
        !keystoreProperties.getProperty("storePassword").isNullOrBlank() &&
        !keystoreProperties.getProperty("keyAlias").isNullOrBlank() &&
        !keystoreProperties.getProperty("keyPassword").isNullOrBlank()
} else {
    false
}

// Single source of truth for release version: repo-root VERSION file (e.g. "0.0.1", future "1.0.0").
val rawRepoVersion = providers.fileContents(rootProject.layout.projectDirectory.file("../VERSION"))
    .asText
    .orNull
    ?.trim()
    ?: error("Missing repo-root VERSION file")
val numericVersionParts = rawRepoVersion.substringBefore("-").substringBefore("+").split(".")
require(numericVersionParts.size == 3 && numericVersionParts.all { it.toIntOrNull() != null }) {
    "Invalid VERSION file content '$rawRepoVersion' (expected MAJOR.MINOR.PATCH)"
}
// Pre-1.0 versions (0.x.y) default to "-alpha" on Android unless VERSION already specifies a prerelease tag.
// Future official releases (e.g. 1.0.0) resolve to plain "1.0.0".
val appVersionName = when {
    rawRepoVersion.contains("-") -> rawRepoVersion
    numericVersionParts[0].toInt() == 0 -> "$rawRepoVersion-alpha"
    else -> rawRepoVersion
}
val appReleaseChannel = if (appVersionName.contains("-")) {
    appVersionName.substringAfter("-").uppercase()
} else {
    "PRODUCTION"
}
// Manually bumped per Android release (1, 2, 3...) — no epoch-minutes.
val appVersionCode = 1
val appName = "OpenVault"

android {
    namespace = "io.openvault.app"
    compileSdk = 36

    defaultConfig {
        applicationId = "io.openvault.app"
        minSdk = 28
        targetSdk = 36
        versionCode = appVersionCode
        versionName = appVersionName

        buildConfigField("String", "DEFAULT_SERVER_URL", "\"$escapedDefaultServerUrl\"")
        buildConfigField("String", "RELEASE_CHANNEL", "\"$appReleaseChannel\"")

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables {
            useSupportLibrary = true
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile").trim())
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias").trim()
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
        debug {
            isMinifyEnabled = false
        }
    }

    splits {
        abi {
            isEnable = true
            reset()
            include("arm64-v8a", "armeabi-v7a", "x86_64")
            isUniversalApk = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
            excludes += "META-INF/versions/9/OSGI-INF/MANIFEST.MF"
        }
    }
}

androidComponents {
    onVariants { variant ->
        variant.outputs.forEach { output ->
            val abi = output.filters
                .find { it.filterType == FilterConfiguration.FilterType.ABI }
                ?.identifier
            if (abi != null && variant.buildType == "release") {
                (output as? VariantOutputImpl)?.outputFileName?.set("$appName-$abi.apk")
            }
        }
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.fragment.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.process)

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.animation)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons)

    implementation(libs.androidx.biometric)
    implementation(libs.androidx.autofill)
    implementation(libs.androidx.credentials)
    implementation(libs.androidx.window)

    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)

    // Audit M-AN-4 (follow-up): SQLCipher encrypts the Room database at rest.
    // Audit M-AN-5 (follow-up): EncryptedSharedPreferences encrypts the prefs file.
    implementation(libs.net.zetetic.sqlcipher)
    implementation(libs.androidx.security.crypto)

    implementation(libs.androidx.camera.core)
    implementation(libs.androidx.camera.camera2)
    implementation(libs.androidx.camera.lifecycle)
    implementation(libs.androidx.camera.view)
    implementation(libs.zxing.core)

    implementation(libs.okhttp)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.bouncycastle.prov)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    debugImplementation(libs.androidx.compose.ui.tooling)
}

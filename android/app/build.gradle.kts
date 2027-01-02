import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val sdkKeys = Properties().apply {
    val source = file(System.getProperty("user.home") + "/BigChatKeys/android-sdk.properties")
    if (source.isFile) source.inputStream().use { load(it) }
}

// Only the official application ID is registered with the vivo console.
val vivoAppId = sdkKeys.getProperty("official.vivo.appId", "").trim()
val vivoAppKey = sdkKeys.getProperty("official.vivo.appKey", "").trim()
require(vivoAppId.isEmpty() == vivoAppKey.isEmpty()) {
    "请同时配置 official.vivo.appId 和 official.vivo.appKey"
}
val vivoConfigured = vivoAppId.isNotEmpty()

android {
    namespace = "com.example.flutter_base"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.yxcod.bigchat"
        manifestPlaceholders["JPUSH_CHANNEL"] = "developer-default"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("officialKey") {
            storeFile = file(System.getProperty("user.home") + "/BigChatKeys/bigchat-official.jks")
            storePassword = System.getenv("BIGCHAT_STORE_PASSWORD")
            keyAlias = "bigchat"
            keyPassword = System.getenv("BIGCHAT_KEY_PASSWORD")
        }
    }

    flavorDimensions += "edition"
    productFlavors {
        for (edition in listOf("official", "dev")) {
            create(edition) {
                dimension = "edition"
                val production = edition == "official"
                if (!production) applicationIdSuffix = ".dev"
                signingConfig = signingConfigs.getByName(if (production) "officialKey" else "debug")
                manifestPlaceholders["appLabel"] = if (production) "全信" else "全信测试版"
                manifestPlaceholders["JPUSH_PKGNAME"] =
                    if (production) "com.yxcod.bigchat" else "com.yxcod.bigchat.dev"
                val pushKey = sdkKeys.getProperty("$edition.jpush", "").trim()
                if (production && vivoConfigured) {
                    require(pushKey.isNotEmpty()) { "vivo 推送需要同时配置极光 AppKey" }
                    manifestPlaceholders["VIVO_APPID"] = vivoAppId
                    manifestPlaceholders["VIVO_APPKEY"] = vivoAppKey
                }
                manifestPlaceholders["JPUSH_APPKEY"] = pushKey
                resValue("string", "bigchat_push_key", pushKey)
                resValue("string", "bigchat_map_key", sdkKeys.getProperty("$edition.baidu", "").trim())
            }
        }
    }

    buildTypes {
        release {
            // Baidu's Flutter SDK 4.0.1 uses anonymous Gson TypeToken classes
            // across its coordinate and POI method channels. AGP full-mode R8
            // rewrites those reflective generic types and breaks release only.
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    if (vivoConfigured) {
        // Match the JPush version used by jpush_flutter 3.5.6.
        add("officialImplementation", "cn.jiguang.sdk.plugin:vivo:6.2.0")
    }
    // The Flutter wrapper exposes this dependency only internally, while the
    // app-level bootstrap needs SDKInitializer to enforce privacy-first setup.
    implementation("com.baidu.lbsyun:base_flutter:8.1.0")
}

// Never create a debug-signed APK sharing the official application ID.
androidComponents {
    beforeVariants(selector().all()) { variant ->
        if (variant.productFlavors.any { it.second == "official" } && variant.buildType != "release") {
            variant.enable = false
        }
    }
}

tasks.matching { it.name == "preOfficialReleaseBuild" }.configureEach {
    doFirst {
        check(!System.getenv("BIGCHAT_STORE_PASSWORD").isNullOrEmpty() &&
              !System.getenv("BIGCHAT_KEY_PASSWORD").isNullOrEmpty()) {
            "请使用 ~/BigChatKeys/bigchat-sign build 构建正式包"
        }
    }
}

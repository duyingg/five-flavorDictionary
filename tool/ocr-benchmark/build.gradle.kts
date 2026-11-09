plugins {
    id("com.android.application") version "8.13.1"
    id("org.jetbrains.kotlin.android") version "2.3.20"
}

layout.buildDirectory.set(file("D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark/build"))
val checkNativeIntegration = providers.gradleProperty("checkNativeIntegration").orElse("false").get().toBoolean()
val sharedOcrSources = layout.buildDirectory.dir("generated/ocr-sources")
val bundledModels = layout.buildDirectory.dir("generated/model-assets")
val syncModelAssets by tasks.registering(Sync::class) {
    from("D:/ChatGPT/dependence/corpora/ocr/rapidocr") {
        include("ch_PP-OCRv5_rec_mobile.onnx", "PP-OCRv6_rec_small.onnx")
        into("ocr")
    }
    into(bundledModels)
}
val preferenceSource = file("C:/Users/duyin/AppData/Local/Pub/Cache/hosted/pub.dev/shared_preferences_android-2.4.27/android/src/main/kotlin")
val preferenceConstants = layout.buildDirectory.dir("generated/preference-constants")
val syncPreferenceConstants by tasks.registering {
    val original = preferenceSource.resolve("io/flutter/plugins/sharedpreferences/SharedPreferencesPlugin.kt")
    inputs.file(original)
    outputs.dir(preferenceConstants)
    doLast {
        val destination = preferenceConstants.get().file("PreferenceConstants.kt").asFile
        destination.parentFile.mkdirs()
        destination.writeText("package io.flutter.plugins.sharedpreferences\n" +
            original.readLines().filter { it.startsWith("const val ") }.joinToString("\n"))
    }
}
val syncOcrSources by tasks.registering(Sync::class) {
    from("../../android/app/src/main/kotlin")
    include("**/ocr/*.kt")
    include("**/lookup/LookupSessionCoordinator.kt")
    include("**/storage/PreferenceTransactionCoordinator.kt")
    include("**/lookup/DeferredRelease.kt")
    include("**/ScreenOcrSelectionView.kt")
    if (checkNativeIntegration) include("**/ScreenOcr*.kt", "**/FloatingSearchService.kt",
        "**/FloatingDictionaryPanel.kt", "**/PreferenceTransactionsBridge.kt", "**/accessibility/*.kt",
        "**/FloatingSearchBridge.kt", "**/ScreenTextLookupUi.kt", "**/lookup/*.kt")
    into(sharedOcrSources)
}
android {
    namespace = "com.duyingg.ocrbenchmark"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.duyingg.ocrbenchmark"
        minSdk = 24
        targetSdk = 36
        versionCode = 1
        versionName = "1.0-local-test"
    }
    sourceSets["main"].java.apply {
        setSrcDirs(listOf("src/main/kotlin", sharedOcrSources))
        if (checkNativeIntegration) srcDirs("src/check/kotlin", preferenceConstants)
    }
    sourceSets["main"].assets.srcDir(bundledModels)
    androidResources { noCompress += "onnx" }
    buildTypes {
        release {
            isMinifyEnabled = true
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"),
                "../../android/app/proguard-rules.pro")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }
tasks.named("preBuild").configure { dependsOn(syncModelAssets) }
dependencies {
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.23.2")
}
tasks.matching { it.name.startsWith("compile") && it.name.endsWith("Kotlin") }.configureEach {
    dependsOn(syncOcrSources)
    if (checkNativeIntegration) dependsOn(syncPreferenceConstants)
}

// Optional native-source type check; default OCR builds need no compiled app cache or Flutter.
if (checkNativeIntegration) tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    source(fileTree(preferenceSource) {
        include("**/LegacySharedPreferencesPlugin.kt", "**/Messages.g.kt", "**/SharedPreferencesListEncoder.kt", "**/StringListObjectInputStream.kt")
    })
    libraries.from("D:/download/flutter_windows_3.47.0-stable/flutter/bin/cache/artifacts/engine/android-x64/flutter.jar")
}

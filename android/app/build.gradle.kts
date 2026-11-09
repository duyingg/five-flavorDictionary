import java.io.FileInputStream
import java.security.MessageDigest
import java.util.Properties

plugins {
    id("com.android.application")
    // AGP 9 owns Kotlin compilation; Flutter follows the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use(keystoreProperties::load)
}

val sharedDependencies = providers.environmentVariable("CHATGPT_DEPENDENCE")
    .orElse("D:/ChatGPT/dependence")
val ocrModels = listOf(
    "ch_PP-OCRv5_rec_mobile.onnx" to "5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5",
    "PP-OCRv6_rec_small.onnx" to "6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884",
)
abstract class PrepareOcrAssets : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val modelFiles: ConfigurableFileCollection

    @get:Input
    abstract val checksums: MapProperty<String, String>

    @get:OutputDirectory
    abstract val outputDirectory: DirectoryProperty

    @TaskAction
    fun prepare() {
        val sources = modelFiles.files.associateBy { it.name }
        val destination = outputDirectory.get().dir("ocr").asFile
        destination.mkdirs()
        for ((name, expected) in checksums.get()) {
            val source = sources.getValue(name)
            check(source.isFile) { "Missing verified OCR model in shared dependencies: $source" }
            val digest = MessageDigest.getInstance("SHA-256")
            source.inputStream().buffered().use { stream ->
                val buffer = ByteArray(65536)
                while (true) { val count = stream.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
            }
            check(digest.digest().joinToString("") { "%02x".format(it) } == expected) { "OCR model checksum mismatch: $name" }
            source.copyTo(destination.resolve(name), overwrite = true)
        }
    }
}
val prepareOcrAssets by tasks.registering(PrepareOcrAssets::class) {
    val modelRoot = sharedDependencies.map { file("$it/corpora/ocr/rapidocr") }
    modelFiles.from(ocrModels.map { (name, _) -> modelRoot.map { it.resolve(name) } })
    checksums.set(ocrModels.toMap())
    outputDirectory.set(layout.buildDirectory.dir("generated/ocr-assets"))
}

android {
    namespace = "com.duyingg.fiveflavordictionary"
    androidResources { noCompress += "onnx" }
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.duyingg.fiveflavordictionary"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Earlier split APKs reached versionCode 4027. Reserve a higher range
        // so one universal APK can upgrade every installed architecture variant.
        // gradle.properties disables Flutter's per-ABI versionCode offset.
        versionCode = 10000 + flutter.versionCode
        versionName = flutter.versionName
        // Flutter's default filter allows every supported ABI, even when only
        // one target is compiled. Third-party JNI libraries then falsely make
        // the APK installable on ABIs without libflutter/libapp. Match the
        // actual targets; split builds let Flutter configure their own filters.
        if (providers.gradleProperty("split-per-abi").orNull != "true") {
            val abiByPlatform = mapOf(
                "android-arm" to "armeabi-v7a",
                "android-arm64" to "arm64-v8a",
                "android-x64" to "x86_64",
            )
            val platforms = providers.gradleProperty("target-platform")
                .orElse("android-arm,android-arm64,android-x64").get().split(",")
            ndk.abiFilters.clear()
            ndk.abiFilters.addAll(platforms.map { abiByPlatform.getValue(it) })
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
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
            proguardFiles("proguard-rules.pro")
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// App sources and outputs share D:, so they can use incremental compilation.
// External C: Pub-cache plugins retain the cross-drive workaround in gradle.properties.
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    incremental = true
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.23.2")
}

androidComponents {
    onVariants(selector().all()) { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(prepareOcrAssets) { it.outputDirectory }
    }
}

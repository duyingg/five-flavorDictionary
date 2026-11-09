pluginManagement {
    resolutionStrategy.eachPlugin {
        when (requested.id.id) {
            "com.android.application" -> useModule("com.android.tools.build:gradle:${requested.version}")
            "org.jetbrains.kotlin.android" -> useModule("org.jetbrains.kotlin:kotlin-gradle-plugin:${requested.version}")
        }
    }
    repositories {
        maven { url = uri("D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark/maven") }
        google(); mavenCentral(); gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositories {
        maven { url = uri("D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark/maven") }
        google(); mavenCentral()
    }
}
rootProject.name = "DictionaryOcrBenchmark"

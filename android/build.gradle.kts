allprojects {
    repositories {
        maven {
            name = "ProjectSharedOcrRuntime"
            val sharedRoot = providers.environmentVariable("CHATGPT_DEPENDENCE").orElse("D:/ChatGPT/dependence").get()
            url = uri("$sharedRoot/cache/projects/wuwei_dictionary/ocr-benchmark/maven")
            content { includeModule("com.microsoft.onnxruntime", "onnxruntime-android") }
        }
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.dir(providers.provider {
        // Flutter resolves declared outputs but depfiles retain the supplied
        // path. With a Windows junction, mixed aliases can make stale-output
        // cleanup delete newly built kernel/snapshot files. Use one real root.
        val outputRoot = rootProject.file("../build")
        outputRoot.mkdirs()
        // File.canonicalFile does not resolve Windows directory junctions.
        outputRoot.toPath().toRealPath().toFile()
    })
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

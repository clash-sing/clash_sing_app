allprojects {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io")
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // Flutter 插件位于 rootProject 之外（.pub-cache/<name>-<ver> 或本地 override 路径）。
    // 插件升级或切换 dependency_overrides 时子项目名与 build/<name> 不变，
    // Gradle 按相对源目录（PathSensitivity.RELATIVE）判定增量，只重编版本间有改动的 .kt；
    // 但 KGP 的 caches-jvm 按相对 rootProject 的路径索引文件，未改动文件仍指向旧目录，
    // 会导致同模块未改动文件中的符号报 Unresolved reference。
    // 将子项目源码目录路径注册为 Kotlin 编译任务输入：目录不变时正常增量，
    // 目录变化时自动触发该子项目非增量全量重编并重建 caches-jvm。
    val subprojectDirPath = project.projectDir.invariantSeparatorsPath
    tasks.configureEach {
        if (javaClass.name.startsWith("org.jetbrains.kotlin.") &&
            name.startsWith("compile") &&
            name.contains("Kotlin")
        ) {
            inputs.property("subprojectDirPath", subprojectDirPath)
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

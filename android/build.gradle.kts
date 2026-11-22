allprojects {
    repositories {
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/central") }
        google()
        mavenCentral()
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
}
subprojects {
    project.evaluationDependsOn(":app")
}
subprojects {
    // CI（AGP 9.3.1 严格校验）上插件模块自身的 Java/Kotlin 编译目标可能不一致
    // （如 file_picker：Java 11 vs Kotlin 默认 1.8）。除 app 外的所有模块成对
    // 对齐到 11，保证每个模块内部 Java/Kotlin 一致；app 自身保持 Java 17。
    // 注意：AGP 9 下子项目先于根脚本完成评估，这里不能包 afterEvaluate。
    if (project.name != "app") {
        tasks.withType<JavaCompile>().configureEach {
            sourceCompatibility = JavaVersion.VERSION_11.name
            targetCompatibility = JavaVersion.VERSION_11.name
        }
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// 诊断：根脚本执行时子项目已评估完毕，直接打印各模块 android.compileSdk
// （随任意 gradle 构建在配置期输出，用于排查 CI 与本地的差异）。
subprojects.forEach { sp ->
    val androidExt = sp.extensions.findByName("android")
    val sdk = androidExt?.let { ext ->
        try {
            ext.javaClass.methods
                .firstOrNull { it.name == "getCompileSdk" }
                ?.invoke(ext)
        } catch (e: Throwable) {
            "reflect-failed: ${e.message}"
        }
    }
    println("SDKDIAG ${sp.name} compileSdk=$sdk")
}

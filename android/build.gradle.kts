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
    if (project.name == "file_picker") {
        // CI 上 :file_picker 模块以 compileSdk 34 编译（AGP AAR 元数据校验输出），
        // 而其依赖 androidx.core 1.15 / flutter_plugin_android_lifecycle 新版要求 35/36。
        // 仅对该模块把依赖定位到兼容版本；其它插件保持原解析。
        project.configurations.configureEach {
            resolutionStrategy {
                force("androidx.core:core:1.13.1")
                force("androidx.core:core-ktx:1.13.1")
                force("io.flutter:flutter_plugin_android_lifecycle:2.0.2")
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// 诊断：根脚本执行时子项目已评估完毕，打印各模块 flutter.compileSdkVersion
// 与 android 扩展上所有 SDK 相关的属性（随任意 gradle 构建在配置期输出）。
subprojects.forEach { sp ->
    val flutterExt = sp.extensions.findByName("flutter")
    val flutterCompile = flutterExt?.let { f ->
        try {
            f.javaClass.methods
                .firstOrNull { it.name == "getCompileSdkVersion" }
                ?.invoke(f)
        } catch (e: Throwable) {
            "reflect-failed: ${e.message}"
        }
    }
    val androidExt = sp.extensions.findByName("android")
    val sdkInfo = androidExt?.let { ext ->
        try {
            ext.javaClass.methods
                .filter { m ->
                    m.parameterCount == 0 &&
                        (m.name.contains("ompileSdk") || m.name == "getSdkVersion")
                }
                .joinToString { m ->
                    "${m.name}=${try { m.invoke(ext) } catch (e: Throwable) { "err" }}"
                }
        } catch (e: Throwable) {
            "reflect-failed"
        }
    }
    println(
        "SDKDIAG ${sp.name} flutter.compileSdkVersion=$flutterCompile " +
            "androidExt=${androidExt?.javaClass?.name} [$sdkInfo]",
    )
}

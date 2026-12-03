allprojects {
    repositories {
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

// AGP 8+ bắt buộc mỗi module phải khai báo `namespace`.
// Một số plugin cũ trong pub cache (vd. on_audio_query_android) chưa khai báo,
// nên ta gán namespace theo `package` trong AndroidManifest của chúng.
subprojects {
    plugins.withId("com.android.library") {
        val androidExt = extensions.findByName("android")
        if (androidExt != null) {
            val hasNamespace = try {
                val m = androidExt.javaClass.methods.firstOrNull {
                    it.name == "getNamespace" && it.parameterCount == 0
                }
                m?.invoke(androidExt) != null
            } catch (e: Throwable) {
                false
            }
            if (!hasNamespace) {
                val manifest = project.file("src/main/AndroidManifest.xml")
                if (manifest.exists()) {
                    val pkg = Regex("package\\s*=\\s*\"([^\"]+)\"").find(manifest.readText())?.groupValues?.get(1)
                    if (!pkg.isNullOrBlank()) {
                        try {
                            val setter = androidExt.javaClass.methods.firstOrNull {
                                it.name == "namespace" && it.parameterCount == 1
                            }
                            setter?.invoke(androidExt, pkg)
                            logger.lifecycle("Set namespace '$pkg' for module '${project.name}'")
                        } catch (e: Throwable) {
                            logger.warn("Could not set namespace for '${project.name}': ${e.message}")
                        }
                    }
                }
            }
        }
    }
}

// Ép compileSdk cho MỌI plugin lên >= 34.
// Plugin cũ trong pub cache (vd. on_audio_query_android 1.1.0) hardcode
// `compileSdkVersion 33`, trong khi dependency của chúng (exifinterface 1.4.1)
// bắt buộc compile >= 34 -> AGP báo lỗi "requires ... compile against version 34".
// Ứng dụng chính đã dùng flutter.compileSdkVersion (36) nên chỉ cần nâng plugin.
//
// AGP 9 dùng API mới: `compileSdk { version = release(apiLevel) }`.
// `compileSdk` đọc được là thuộc tính Integer của DSL (getCompileSdk()),
// còn `compileSdk { ... }` là hàm cấu hình block.
//
// Gán SAU khi plugin tự khai báo `compileSdkVersion 33`: dùng
// `project.afterEvaluate` với cờ `evaluated` để không ném lỗi khi project
// đã được evaluate xong (app thường được evaluate trước các plugin).
subprojects {
    val androidProject = this
    if (!androidProject.state.executed) {
        androidProject.afterEvaluate {
            plugins.withId("com.android.library") {
                extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
                    val current = compileSdk
                    if (current != null && current < 34) {
                        compileSdk { version = release(34) }
                    }
                }
            }
        }
    } else {
        plugins.withId("com.android.library") {
            extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
                val current = compileSdk
                if (current != null && current < 34) {
                    compileSdk { version = release(34) }
                }
            }
        }
    }
}

// Đồng bộ JVM target cho MỌI module (app + plugin) về Java 17.
// Plugin cũ (vd. on_audio_query_android) khai báo Java 11 / Kotlin mặc định 21
// -> AGP báo lỗi "Inconsistent JVM Target Compatibility".
subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
            compileOptions {
                // AGP 9 "finalize" các giá trị khi plugin đã cấu hình xong,
                // nên chỉ gán khi chưa được set (tránh lỗi "has been finalized").
                try {
                    sourceCompatibility = JavaVersion.VERSION_17
                } catch (e: Throwable) {
                    logger.info("sourceCompatibility of '${project.name}' already finalized")
                }
                try {
                    targetCompatibility = JavaVersion.VERSION_17
                } catch (e: Throwable) {
                    logger.info("targetCompatibility of '${project.name}' already finalized")
                }
            }
        }
    }
    plugins.withId("org.jetbrains.kotlin.android") {
        extensions.configure<org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension>("kotlin") {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

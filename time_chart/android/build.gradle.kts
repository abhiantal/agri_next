
// =================================================================
//  android/build.gradle.kts (PROJECT LEVEL)
// ⚠️ NO buildscript block — settings.gradle.kts handles all plugins
// =================================================================

allprojects {
    repositories {
        google()
        mavenCentral()
    }
    configurations.configureEach {
        resolutionStrategy.eachDependency {
            if (requested.group == "androidx.test" &&
                requested.name == "runner" &&
                requested.version == "1.2+"
            ) {
                useVersion("1.3.0")
            } else if (requested.group == "androidx.test" &&
                requested.name == "rules" &&
                requested.version == "1.2+"
            ) {
                useVersion("1.2.0")
            } else if (requested.group == "androidx.test.espresso" &&
                requested.name == "espresso-core" &&
                requested.version == "3.3+"
            ) {
                useVersion("3.3.0")
            }
        }
    }
}

rootProject.buildDir = file("../build")
subprojects {
    project.buildDir = file("${rootProject.buildDir}/${project.name}")
}



subprojects {
    if (name != "app") {
        evaluationDependsOn(":app")
    }
}

// 🔥 Universal Fix for plugins missing 'namespace' (Required by AGP 8.0+) & legacy compileSdkVersion
subprojects {
    if (name == "app") return@subprojects

    val fixSubproject: Project.() -> Unit = {
        val android = extensions.findByName("android")
        if (android != null) {
            val getNamespace = android.javaClass.methods.find { it.name == "getNamespace" }
            val setNamespace = android.javaClass.methods.find { it.name == "setNamespace" }

            if (getNamespace != null && setNamespace != null) {
                val currentNamespace = getNamespace.invoke(android)
                if (currentNamespace == null) {
                    val manifestFile = file("src/main/AndroidManifest.xml")
                    if (manifestFile.exists()) {
                        val manifestXml = manifestFile.readText()
                        val packageMatch = Regex("package=[\"']([^\"']+)[\"']").find(manifestXml)
                        if (packageMatch != null) {
                            val packageName = packageMatch.groupValues[1]
                            println("Applying namespace fix for project $name: $packageName")
                            setNamespace.invoke(android, packageName)
                        }
                    }
                }
            }

            // Fix compileSdk for older plugins (e.g. flutter_app_badger with compileSdkVersion 29 causing lStar error)
            if (name == "flutter_app_badger") {
                val compileMethods = android.javaClass.methods.filter {
                    it.name in listOf("compileSdkVersion", "setCompileSdkVersion") &&
                    it.parameterTypes.size == 1 &&
                    it.parameterTypes[0] == Int::class.javaPrimitiveType
                }
                for (method in compileMethods) {
                    try {
                        method.invoke(android, 35)
                        println("Applied compileSdkVersion 35 fix for $name")
                    } catch (_: Exception) {}
                }
            }
        }

        // Align Java toolchain to installed Java 21 so plugins requiring toolchains don't stall or fail
        val javaExtension = extensions.findByType(JavaPluginExtension::class.java)
        if (javaExtension != null) {
            javaExtension.toolchain.languageVersion.set(JavaLanguageVersion.of(21))
        }
    }

    if (state.executed) {
        fixSubproject()
    } else {
        afterEvaluate {
            fixSubproject()
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.buildDir)
}
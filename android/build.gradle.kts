allprojects {
    repositories {
        google()
        mavenCentral()
        maven {
            url = uri("https://jitpack.io")
        }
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
// Some plugins hardcode an old compileSdk (devicelocale before 0.8.2 used 33)
// while their AndroidX dependencies require 34+, which fails
// checkReleaseAarMetadata. Raise any library below the app's compileSdk.
// Must stay above evaluationDependsOn: afterEvaluate has to be registered
// before the project is evaluated.
subprojects {
    afterEvaluate {
        extensions
            .findByType(com.android.build.api.dsl.LibraryExtension::class.java)
            ?.let { android ->
                val current = android.compileSdk
                if (current != null && current < 36) {
                    android.compileSdk = 36
                }
            }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

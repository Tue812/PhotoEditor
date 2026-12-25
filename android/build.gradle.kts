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
    if (name == "image_picker_android" && JavaVersion.current() < JavaVersion.VERSION_21) {
        pluginManager.withPlugin("com.android.library") {
            // CommentDetector calls Java 21's List.removeLast on ExifDataCopier.java.
            extensions.configure<com.android.build.api.dsl.LibraryExtension> {
                lint.disable.addAll(listOf("EasterEgg", "StopShip"))
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

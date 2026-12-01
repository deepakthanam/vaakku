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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Lint in AGP 9.3.1 crashes on JDK 17 (it calls List.removeLast, added in 21).
// Remove this block when building with JDK 21.
if (JavaVersion.current() < JavaVersion.VERSION_21) {
    allprojects {
        tasks.configureEach {
            if (name.startsWith("lintVital")) enabled = false
        }
    }
}

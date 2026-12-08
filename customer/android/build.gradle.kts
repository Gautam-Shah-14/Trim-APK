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

// CameraX 1.5.x needs concurrent-futures at compile time but the Flutter
// camera plugin doesn't declare it. Inject it after all projects are evaluated.
gradle.projectsEvaluated {
    rootProject.subprojects.forEach { sub ->
        if (sub.plugins.hasPlugin("com.android.library")) {
            sub.dependencies.add("implementation", "androidx.concurrent:concurrent-futures:1.2.0")
        }
    }
}


tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

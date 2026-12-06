
plugins {
    id("com.google.gms.google-services") version "4.4.4" apply false
    // Declared next to google-services (same classloader: Crashlytics looks it up).
    id("com.google.firebase.crashlytics") version "3.0.6" apply false
}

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
// Some Flutter plugins (e.g. agora_rtc_engine) still compile against android-31,
// but their AndroidX deps need >= 34. Raise old library compileSdk to 36.
subprojects {
    afterEvaluate {
        extensions.findByType<com.android.build.gradle.LibraryExtension>()?.let { lib ->
            val current = lib.compileSdk ?: 0
            if (current in 1..35) lib.compileSdk = 36
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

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
// Modo prueba (CP01–CP18 en el teléfono): se activa con
// `--dart-define=MODO_PRUEBA=true`. Flutter entrega los dart-define a Gradle
// codificados en Base64. La variante usa otro applicationId (.prueba) y otra
// etiqueta para no mezclar sus datos con la aplicación normal ni con CP04.
// Se configura aquí, y no en app/build.gradle.kts, porque ese archivo forma
// parte de la identidad de código de CP04 (scripts/identidad_cp04.ps1).
// Debe registrarse antes de evaluationDependsOn(":app"), que evalúa la app.
val modoPrueba = (findProperty("dart-defines") as String? ?: "")
    .split(",")
    .filter { it.isNotBlank() }
    .map { String(java.util.Base64.getDecoder().decode(it)) }
    .contains("MODO_PRUEBA=true")
val cp04Aislado = findProperty("cp04Aislado") == "true"

if (modoPrueba && !cp04Aislado) {
    project(":app") {
        plugins.withId("com.android.application") {
            extensions.configure<com.android.build.api.variant.ApplicationAndroidComponentsExtension>(
                "androidComponents"
            ) {
                finalizeDsl { android ->
                    android.buildTypes.forEach { it.applicationIdSuffix = ".prueba" }
                    android.defaultConfig.manifestPlaceholders["appLabel"] = "Campo CNN PRUEBA"
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

// tflite_flutter 0.12.1 compiles Java for JVM 11. Match its Kotlin target to
// avoid the Gradle JVM compatibility check failing when the host JDK is newer.
subprojects {
    if (name == "tflite_flutter") {
        plugins.withId("org.jetbrains.kotlin.android") {
            tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
            }
        }
    }

    if (name == "file_picker") {
        afterEvaluate {
            extensions.configure<com.android.build.gradle.LibraryExtension>("android") {
                compileSdk = 36
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

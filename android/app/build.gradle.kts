import java.util.Properties
import org.gradle.api.Action
import org.gradle.api.GradleException
import org.gradle.api.execution.TaskExecutionGraph

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeyProperties = Properties()
val releaseKeyPropertiesFile = rootProject.file("key.properties")
if (releaseKeyPropertiesFile.isFile) {
    releaseKeyPropertiesFile.inputStream().use { releaseKeyProperties.load(it) }
}

fun releaseSetting(propertyName: String, envName: String): String? =
    releaseKeyProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }
        ?: System.getenv(envName)?.takeIf { it.isNotBlank() }

val releaseStoreFile = releaseSetting("storeFile", "ANDROID_KEYSTORE_PATH")
    ?.let { rootProject.file(it) }
val releaseStorePassword = releaseSetting("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = releaseSetting("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword =
    releaseSetting("keyPassword", "ANDROID_KEY_PASSWORD") ?: releaseStorePassword

val releaseSigningError: String? = when {
    releaseStoreFile == null ->
        "storeFile / ANDROID_KEYSTORE_PATH is not set"
    releaseStoreFile?.isFile != true ->
        "release keystore does not exist: ${releaseStoreFile?.path ?: "?"}"
    releaseStorePassword == null ->
        "storePassword / ANDROID_KEYSTORE_PASSWORD is not set"
    releaseKeyAlias == null ->
        "keyAlias / ANDROID_KEY_ALIAS is not set"
    else -> null
}

android {
    namespace = "app.podsbridge"
    compileSdk = 35

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "app.podsbridge"
        minSdk = 29
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningError == null) {
            create("release") {
                storeFile = releaseStoreFile!!
                storePassword = releaseStorePassword!!
                keyAlias = releaseKeyAlias!!
                keyPassword = releaseKeyPassword!!
                storeType = "PKCS12"
            }
        }
    }

    buildTypes {
        release {
            if (releaseSigningError == null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

val appProject = project
gradle.taskGraph.whenReady(object : Action<TaskExecutionGraph> {
    override fun execute(graph: TaskExecutionGraph) {
        val releaseRequested = graph.allTasks.any { task ->
            task.project == appProject && task.name.contains("Release")
        }
        if (releaseRequested && releaseSigningError != null) {
            throw GradleException(
                "Release signing is not configured ($releaseSigningError). " +
                    "Set android/key.properties locally, or ANDROID_KEYSTORE_PATH / " +
                    "ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS in CI. " +
                    "See SIGNING.md."
            )
        }
    }
})

flutter {
    source = "../.."
}

dependencies {
    // 媒体封面主色（legacy androidx.palette:palette-ktx:1.0.0）
    implementation("androidx.palette:palette-ktx:1.0.0")
    // 隐藏 API 豁免：BluetoothSocket 构造器 / SystemProperties 读取
    implementation("org.lsposed.hiddenapibypass:hiddenapibypass:4.3")
    // Shizuku 特权通道（legacy 13.1.5）
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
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

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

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

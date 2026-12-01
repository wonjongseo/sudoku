plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.dailygrid.daily_sudoku"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.dailygrid.daily_sudoku"
        minSdk = 26
        targetSdk = 35
        versionCode = 100003
        versionName = "1.1.1"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Use the Flutter asset as the single source for the native icon and overlay.
val logoResources = layout.buildDirectory.dir("generated/lockin/res")
val prepareLogo by tasks.registering(Copy::class) {
    from(rootProject.file("../lockin.png"))
    into(logoResources.map { it.dir("drawable-xxxhdpi") })
}

android {
    sourceSets.getByName("main").res.srcDir(logoResources)
    namespace = "dev.personal.lockin"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_11.toString() }
    defaultConfig {
        applicationId = "dev.personal.lockin"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    buildTypes {
        release {
            // Personal sideload builds only. Use a private release key before distribution.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
tasks.named("preBuild") { dependsOn(prepareLogo) }
dependencies { testImplementation("junit:junit:4.13.2") }
flutter { source = "../.." }

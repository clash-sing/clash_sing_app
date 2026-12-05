import java.io.FileInputStream
import java.util.Properties

plugins {
    id("base")
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val localProps = Properties()
val localPropsFile = rootProject.file("local.properties")
if (localPropsFile.exists()) {
    localProps.load(FileInputStream(localPropsFile))
}

// mmkv Dart 包与原生 com.tencent:mmkv AAR 必须同版（cbridge 签名跨大版本不兼容），
// 以 pubspec.lock 实际解析的 mmkv 版本为单一事实源自动配对；
// 无 lock 场景（本模块脱离宿主 app 独立构建）兜底主干版本。
// 注意正则须锚定整名 mmkv + 换行：lock 中存在 mmkv_android / mmkv_ios 等前缀撞名条目。
fun mmkvVersion(): String {
    val lock = rootProject.file("../pubspec.lock")
    if (!lock.exists()) return "2.4.2"
    // pub 在 Windows 上写入 CRLF 行尾，而正则的 `.` 不匹配 \r，
    // 先归一化为 LF 再匹配，否则换行锚定失配、永远落到兜底版本。
    return Regex("""name:\s*mmkv\s*\n(?:.*\n)*?\s*version:\s*"?(\d+\.\d+\.\d+)""")
        .find(lock.readText().replace("\r\n", "\n"))?.groupValues?.get(1) ?: "2.4.2"
}

// 排查/验证用：cd android && ./gradlew -q :app:printMmkvVersion
tasks.register("printMmkvVersion") {
    doLast { println("mmkv(AAR) = ${mmkvVersion()}") }
}

android {
    namespace = "com.cs.clash_sing_app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.cs.clash_sing_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val jksFile = file("release.keystore")
    signingConfigs {
        create("release") {
            keyAlias = localProps["keyAlias"] as String?
            keyPassword = localProps["keyPassword"] as String?
            storeFile = jksFile
            storePassword = localProps["storePassword"] as String?
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // 原生库（libbox.so 等）压缩存放。AGP 默认不压缩，好处是装好后不用再解出一份、
    // 从 Google Play 下载时 Play 能压得更小；但本应用的 APK 从 GitHub Release 直接下载，
    // 拿不到后一条好处，不压缩时 .so 占了包的九成以上。压缩后下载的包小很多，
    // 代价是安装时系统把 .so 解压到应用目录，按 ABI 分的包装好后的占用多一些。
    // 以后改从 Google Play 发布时，重新评估这一项。
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    splits {
        abi {
            isEnable = true
            reset()
            // 按本次构建的 target-platform 动态圈定 ABI（静态 include 会无视 flutter 的
            // --target-platform 限制，导致主干车道仍产出启动即崩的 v7a 分包）：
            // 主干车道传 android-arm64,android-x64 → 不出 v7a；32 位车道传 android-arm → 只出 v7a。
            // 直接跑 gradlew 时缺省全 ABI，保持旧行为。
            val targetPlatforms =
                (project.findProperty("target-platform") as? String)
                    ?: "android-arm,android-arm64,android-x64"
            val abis = targetPlatforms.split(",").mapNotNull { p ->
                when (p.trim()) {
                    "android-arm" -> "armeabi-v7a"
                    "android-arm64" -> "arm64-v8a"
                    "android-x64" -> "x86_64"
                    else -> null
                }
            }
            include(*abis.toTypedArray())
            isUniversalApk = true
        }
    }

    dependencies {
        coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
        implementation("com.tencent:mmkv:${mmkvVersion()}")
        modules {
            module("com.tencent:mmkv-static") {
                replacedBy("com.tencent:mmkv", "Using mmkv for flutter")
            }
            module("com.tencent:mmkv-shared") {
                replacedBy("com.tencent:mmkv", "Using mmkv for flutter")
            }
        }
    }

}

base {
    archivesName = "ClashSing-${flutter.versionName}"
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

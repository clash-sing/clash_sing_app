package com.cs.clash_sing_app

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import android.util.DisplayMetrics
import androidx.core.graphics.createBitmap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.cs.clash_sing_app_channel"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getLauncherApps" -> {
                    getLauncherApps(result)
                }
                "getAllApps" -> {
                    getAllApps(result)
                }
                "getAppIcon" -> {
                    getAppIcon(call, result)
                }
                "isTv" -> {
                    // 双重检测：uiMode 为 TV，或设备声明 leanback 特性（部分盒子 uiMode 返回 NORMAL）
                    val uiMode = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
                    val isTv = uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
                    result.success(isTv)
                }
                "stableDensity" -> {
                    // 这台设备出厂时的屏幕密度（不随「显示大小」设置变），换算成像素比
                    result.success(DisplayMetrics.DENSITY_DEVICE_STABLE / 160.0)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun getAllApps(result: MethodChannel.Result) {
        thread {
            try {
                val packageInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(
                        PackageManager.GET_PERMISSIONS.toLong()
                    ))
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getInstalledPackages(PackageManager.GET_PERMISSIONS)
                }
                // 2. 过滤逻辑
                val filteredApps = packageInfos.filter { packageInfo ->
                    // 获取该应用声明的所有权限
                    val requestedPermissions = packageInfo.requestedPermissions
                    if (packageInfo.packageName == packageName) {
                        return@filter false
                    } else if (requestedPermissions.isNullOrEmpty()) {
                        return@filter true
                    } else {
                        // 检查权限列表中是否包含 INTERNET 权限
                        return@filter requestedPermissions.contains(android.Manifest.permission.INTERNET)
                    }
                }.distinctBy {
                    it.packageName
                }
                val apps = filteredApps.map {
                    val appInfo = packageManager.getApplicationInfo(it.packageName, 0)
                    // 使用位运算检查标志位
                    val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                    val isUpdatedSystem = (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
                    val isSystemApp = isSystem || isUpdatedSystem
                    mapOf(
                        "appName" to appInfo.loadLabel(packageManager).toString(),
                        "packageName" to it.packageName,
                        "firstInstallTime" to it.firstInstallTime,
                        "isSystemApp" to isSystemApp
                    )
                }
                runOnUiThread { result.success(apps) }
            } catch (e: Exception) {
                runOnUiThread { result.error("ERROR", e.message, null) }
            }
        }

    }

    private fun getLauncherApps(result: MethodChannel.Result) {
        thread {
            try {
                val intent = Intent(Intent.ACTION_MAIN, null)
                intent.addCategory(Intent.CATEGORY_LAUNCHER)
                var resolveInfoList = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.queryIntentActivities(
                        intent,
                        PackageManager.ResolveInfoFlags.of(0L)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.queryIntentActivities(intent, 0)
                }
                resolveInfoList = resolveInfoList.distinctBy {
                    it.activityInfo.packageName
                }
                resolveInfoList.removeIf {
                    it.activityInfo.packageName == packageName
                }
                val apps = resolveInfoList.map {
                    val packageName = it.activityInfo.packageName
                    val installTime = packageManager.getPackageInfo(
                        packageName, 0
                    ).firstInstallTime
                    val appInfo = packageManager.getApplicationInfo(packageName, 0)
                    // 使用位运算检查标志位
                    val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
                    val isUpdatedSystem = (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
                    val isSystemApp = isSystem || isUpdatedSystem
                    mapOf(
                        "appName" to it.loadLabel(packageManager).toString(),
                        "packageName" to packageName,
                        "firstInstallTime" to installTime,
                        "isSystemApp" to isSystemApp
                    )
                }
                runOnUiThread { result.success(apps) }
            } catch (e: Exception) {
                runOnUiThread { result.error("ERROR", e.message, null) }
            }
        }
    }

    private fun getAppIcon(call: MethodCall, result: MethodChannel.Result) {
        val packageName = call.argument<String>("package")
        if (packageName == null) {
            result.error("INVALID_ARGUMENT", "Package name is null", null)
            return
        }
        thread {
            try {
                val drawable = packageManager.getApplicationIcon(packageName)
                val bitmap = if (drawable is BitmapDrawable) {
                    drawable.bitmap
                } else {
                    val width = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else 100
                    val height = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else 100
                    val bitmap = createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bitmap)
                    drawable.setBounds(0, 0, canvas.width, canvas.height)
                    drawable.draw(canvas)
                    bitmap
                }
                val stream = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.PNG, 80, stream)
                val bytes = stream.toByteArray()

                runOnUiThread {
                    result.success(bytes)
                }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("NOT_FOUND", "Icon not found for ${e.message}", null)
                }
            }
        }
    }

}

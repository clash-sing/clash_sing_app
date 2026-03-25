package com.cs.clash_sing_app

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import androidx.core.graphics.createBitmap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.cs.clash_sing_app_channel"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getLauncherApps" -> {
                    thread {
                        try {
                            val intent = Intent(Intent.ACTION_MAIN, null)
                            intent.addCategory(Intent.CATEGORY_LAUNCHER)
                            val resolveInfoList = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.queryIntentActivities(
                                    intent,
                                    PackageManager.ResolveInfoFlags.of(0L)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.queryIntentActivities(intent, 0)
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
                "getAppIcon" -> {
                    val packageName = call.argument<String>("package")
                    if (packageName == null) {
                        result.error("INVALID_ARGUMENT", "Package name is null", null)
                        return@setMethodCallHandler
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
                                result.error("NOT_FOUND", "Icon not found for $packageName", null)
                            }
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }
}

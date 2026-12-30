package com.cs.clash_sing_app

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.util.DisplayMetrics
import androidx.core.content.FileProvider
import androidx.core.graphics.createBitmap
import androidx.core.net.toUri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.nekohasekai.sfa.bg.ServiceNotification
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.cs.clash_sing_app_channel"
        // 一键导入链接的通道，Dart 侧是 lib/src/common/import_link_service.dart
        private const val IMPORT_LINK_CHANNEL = "com.cs.clash_sing_app/import_link"
        // 点了通知上的「选节点」或「VPN 已断开」、App 已经在运行时用的通道，Dart 侧是 lib/src/common/open_proxies_request.dart
        private const val OPEN_PROXIES_CHANNEL = "com.cs.clash_sing_app/open_proxies"
        private const val STATE_PENDING_IMPORT_LINKS = "pendingImportLinks"

        // ImportLinkActivity 转来一键导入链接用的 extra（转来的 intent 和桌面图标的一样，见 ImportLinkActivity）
        const val EXTRA_IMPORT_LINK = "com.cs.clash_sing_app.extra.IMPORT_LINK"
    }

    // Dart 第一次来取（takeImportLink）之前收到的一键导入链接（clash://install-config 等），
    // 按到达顺序：启动这个界面的那个，和 Dart 准备好之前又来的。Dart 取走后清掉，之后的直接推过去。
    // 不在 Dart 准备好之前推：没有监听的通道只缓存一条消息，先到的会被后到的挤掉
    private val pendingImportLinks = ArrayList<String>()
    private var importLinksTaken = false
    private var importLinkChannel: MethodChannel? = null
    private var openProxiesChannel: MethodChannel? = null

    // 这个界面是点通知上的「选节点」打开的：第一页是节点页
    private var startOnProxies = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // 从最近任务里重新打开时，系统会再交一次原来的 intent：里面的事已经处理过，不再处理
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        startOnProxies = savedInstanceState == null && !fromHistory && isChooseNode(intent)
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) {
            // 界面重建（含进程被回收后从最近任务恢复）：Dart 是新起的，还没交出去的链接接着排着。
            // 系统会再交一次原来的 intent，它的链接已经排过（或已经交给 Dart），不再算一次
            savedInstanceState.getStringArrayList(STATE_PENDING_IMPORT_LINKS)?.let {
                pendingImportLinks.addAll(it)
            }
            return
        }
        if (!fromHistory) {
            importLinkOf(intent)?.let { pendingImportLinks.add(it) }
        }
    }

    override fun getInitialRoute(): String? = if (startOnProxies) "/proxies" else super.getInitialRoute()

    override fun onStart() {
        SubscriptionUpdateJob.yieldToUi(this)
        super.onStart()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putStringArrayList(STATE_PENDING_IMPORT_LINKS, ArrayList(pendingImportLinks))
    }

    // App 已经在运行时，ImportLinkActivity 转来的链接从这里进来（launchMode 是 singleTop，转的时候带 SINGLE_TOP）
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isChooseNode(intent)) openProxiesChannel?.invokeMethod("openProxies", null)
        // 没连上的原因写在主页
        if (intent.getBooleanExtra(ServiceNotification.EXTRA_SHOW_HOME, false)) {
            openProxiesChannel?.invokeMethod("openHome", null)
        }
        val link = importLinkOf(intent) ?: return
        if (importLinksTaken) {
            importLinkChannel?.invokeMethod("importLink", link)
        } else {
            pendingImportLinks.add(link)
        }
    }

    // ImportLinkActivity 转来的链接；具体格式由 Dart 校验
    private fun importLinkOf(intent: Intent?): String? = intent?.getStringExtra(EXTRA_IMPORT_LINK)

    private fun isChooseNode(intent: Intent?): Boolean =
        intent?.getBooleanExtra(ServiceNotification.EXTRA_CHOOSE_NODE, false) == true

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        openProxiesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OPEN_PROXIES_CHANNEL)
        importLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            IMPORT_LINK_CHANNEL
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeImportLink") {
                    result.success(ArrayList(pendingImportLinks))
                    pendingImportLinks.clear()
                    importLinksTaken = true
                } else {
                    result.notImplemented()
                }
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SubscriptionUpdateJob.CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "schedule" -> {
                    SubscriptionUpdateJob.schedule(this, (call.arguments as Number?)?.toLong())
                    result.success(null)
                }
                "waitForUpdateToStop" -> waitForUpdateToStop(result)
                else -> result.notImplemented()
            }
        }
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
                "canInstallApk" -> {
                    result.success(packageManager.canRequestPackageInstalls())
                }
                // 下面两个打不开时（有的电视盒子没有对应的系统界面）会抛异常，通道把它转成 Dart 的错误，
                // 由 Dart 引导去下载页
                "openInstallSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, "package:$packageName".toUri())
                    )
                    result.success(null)
                }
                "installApk" -> {
                    installApk(call.argument<String>("path")!!)
                    result.success(null)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    // 打开系统的安装界面。在新任务里打开、不要求返回结果：装完停在系统的「已安装」，上面有「打开」；
    // 要求返回结果时，装完直接回到桌面
    private fun installApk(path: String) {
        // 系统只对包名相同的应用比对签名：包名不同会当成另一个应用装上，所以先核对包名
        check(packageManager.getPackageArchiveInfo(path, 0)?.packageName == packageName) {
            "not a package of $packageName"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.update", File(path))
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }

    // 更新进程只要写完手上的内容，通常很快；最多等 10 秒，不让界面一直等
    private fun waitForUpdateToStop(result: MethodChannel.Result) {
        thread {
            val deadline = SystemClock.elapsedRealtime() + 10_000
            while (SubscriptionUpdateJob.isUpdating(this) && SystemClock.elapsedRealtime() < deadline) {
                Thread.sleep(50)
            }
            runOnUiThread { result.success(null) }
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

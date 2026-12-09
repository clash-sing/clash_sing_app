package com.cs.clash_sing_app

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle

/**
 * 订阅面板「一键导入」链接的入口（manifest 里 BROWSABLE 的 intent-filter 挂在这里）：
 * 把链接转给 MainActivity，自己马上结束，不显示界面。
 *
 * 浏览器、App 内置网页不带 FLAG_ACTIVITY_NEW_TASK 打开链接时，接链接的 Activity 建在对方的任务里。
 * MainActivity 直接接的话，App 已经在运行时会在对方的任务里再起一个 MainActivity，连同第二个
 * Flutter 引擎。这里加上 NEW_TASK 转一手，链接总是交给 App 自己任务里的 MainActivity：
 * 它在最上面时走 onNewIntent；上面还开着别的界面时先关掉它们，不在上面再起一个。
 * 这些界面包括系统的文件选择、VPN 授权框和权限申请框：它们开在 App 的任务里，
 * 这时打开链接等于取消，App 收到的是用户没选、没同意。
 *
 * 转过去的 intent 和桌面图标启动 App 的 intent 一样（MAIN 加启动器的 category，见 launcherCategory），
 * 链接只放在 extra 里：
 * - 冷启动时它是任务的根 intent；App 已在运行时带 CLEAR_TOP 转过去，系统也会把它设成任务的 intent。
 *   它和桌面图标的 intent 不一样的话，之后 App 任务里盖着别的界面（例如文件选择、VPN 授权框）时
 *   点桌面图标，系统会在上面再起一个 MainActivity，连同第二个 Flutter 引擎。
 * - 系统保存最近任务时会把根 intent 的 data 一起存下来，链接里可能有订阅的令牌，所以不放在 data 里。
 */
class ImportLinkActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 只转链接本身：对方 intent 里的标志和附加数据不带过去
        val link = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.dataString
        if (savedInstanceState == null && link != null) {
            startActivity(
                Intent(Intent.ACTION_MAIN)
                    .setClass(this, MainActivity::class.java)
                    .addCategory(launcherCategory())
                    .putExtra(MainActivity.EXTRA_IMPORT_LINK, link)
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP
                    )
            )
        }
        finish()
    }

    // 桌面启动 App 用的 category。App 的任务还开着时沿用那个任务的：它是当初桌面启动时用的那个，
    // 这次转发也会进那个任务。没有开着的任务时按设备猜：有 leanback 特性（电视）的桌面一般用
    // LEANBACK_LAUNCHER，其余用 LAUNCHER
    private fun launcherCategory(): String {
        val launchers = setOf(Intent.CATEGORY_LAUNCHER, Intent.CATEGORY_LEANBACK_LAUNCHER)
        val current = getSystemService(ActivityManager::class.java)?.appTasks?.firstNotNullOfOrNull { task ->
            // 任务刚好在这时被移除，取信息会抛 IllegalArgumentException
            val info = runCatching { task.taskInfo }.getOrNull()
            // 只认还有界面的任务（最近任务里留着的旧记录不算），并且是桌面启动或转发建的（不带 data；
            // 带 data 的文档任务系统不会拿来接这次转发）
            info?.baseIntent?.takeIf {
                info.numActivities > 0 && it.component?.className == MainActivity::class.java.name && it.data == null
            }?.categories?.firstOrNull { it in launchers }
        }
        return current ?: if (packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)) {
            Intent.CATEGORY_LEANBACK_LAUNCHER
        } else {
            Intent.CATEGORY_LAUNCHER
        }
    }
}

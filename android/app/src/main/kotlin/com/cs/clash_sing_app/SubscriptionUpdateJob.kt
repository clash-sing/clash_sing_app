package com.cs.clash_sing_app

import android.app.ActivityManager
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Process
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * 界面进程不在、VPN 连着时更新到期的订阅。更新的代码在 Dart 侧
 * （lib/src/common/background_subscription_update.dart），这里只负责起引擎和排时间。
 *
 * 跑在单独的进程（:update）里，做完就结束进程，内存马上还给系统。中途要停时只通知 Dart：它中断下载，
 * 写完手上的内容、关好数据库，回报 finish 以后进程才结束。
 */
class SubscriptionUpdateJob : JobService() {
    companion object {
        const val CHANNEL = "com.cs.clash_sing_app/subscription_update"
        private const val JOB_ID = 7101
        private const val LOW_MEMORY_RETRY_MS = 30 * 60 * 1000L
        private const val DART_LIBRARY =
            "package:clash_sing_app/src/common/background_subscription_update.dart"

        /** 过 [delayMs] 毫秒后更新；为空时取消。 */
        fun schedule(context: Context, delayMs: Long?) {
            val scheduler = context.getSystemService(JobScheduler::class.java)
            if (delayMs == null) {
                scheduler.cancel(JOB_ID)
                return
            }
            scheduler.schedule(
                JobInfo.Builder(JOB_ID, ComponentName(context, SubscriptionUpdateJob::class.java))
                    .setMinimumLatency(delayMs)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .build()
            )
        }

        /** 界面到前台了：取消任务，之后由界面更新。正在更新的会收到 [onStopJob]，写完手上的内容再退出。 */
        fun yieldToUi(context: Context) {
            context.getSystemService(JobScheduler::class.java).cancel(JOB_ID)
        }

        /** 更新进程还在不在。界面启动、自动更新都等它退出以后才读写数据库，不和它同时写。 */
        fun isUpdating(context: Context): Boolean =
            context.getSystemService(ActivityManager::class.java).runningAppProcesses
                ?.any { it.processName == "${context.packageName}:update" } == true
    }

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var stopped = false
    private var finished = false
    private var destroyed = false
    private var nextDelayMs: Long? = null

    override fun onStartJob(params: JobParameters): Boolean {
        // 没连着就不更新，也不再排：下次离开 App 前台时会重新排
        if (!isKernelRunning()) return false
        // 起引擎要几十 MB 内存。内存紧张时再起，系统可能把内核进程结束掉、VPN 断开：过一会儿再试
        if (isMemoryLow()) {
            nextDelayMs = LOW_MEMORY_RETRY_MS
            return false
        }
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext)
        this.engine = engine
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "finish") {
                    finished = true
                    result.success(null)
                    if (!stopped) {
                        nextDelayMs = (call.arguments as Number?)?.toLong()
                        jobFinished(params, false)
                    }
                    exitWhenDone()
                } else {
                    result.notImplemented()
                }
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(), DART_LIBRARY, "backgroundSubscriptionUpdate"
            )
        )
        return true
    }

    // 中途叫停：App 到前台取消了任务，或系统叫停（断网、超时）。系统叫停的，过一会儿再跑一次
    override fun onStopJob(params: JobParameters): Boolean {
        stopped = true
        channel?.invokeMethod("stop", null)
        return !finished
    }

    override fun onDestroy() {
        super.onDestroy()
        destroyed = true
        exitWhenDone()
    }

    // 服务结束和 Dart 收尾完成，哪个先到都可能；两个都到了才结束进程。
    // 没起引擎的（没连着、内存紧张，或还没开始就取消了）没有要收尾的，服务结束就行
    private fun exitWhenDone() {
        if (!destroyed || (engine != null && !finished)) return
        // 任务已经结束才排下一次：编号相同，在运行时排会把自己停掉
        nextDelayMs?.let { schedule(applicationContext, it) }
        engine?.destroy()
        Process.killProcess(Process.myPid())
    }

    private fun isMemoryLow(): Boolean = ActivityManager.MemoryInfo()
        .also { getSystemService(ActivityManager::class.java).getMemoryInfo(it) }
        .lowMemory

    // 内核在 :remote 进程里以前台服务运行；没连着时那个进程可能还在，但不是前台服务
    private fun isKernelRunning(): Boolean {
        @Suppress("DEPRECATION") // 对自己的服务仍然有效
        return getSystemService(ActivityManager::class.java)
            .getRunningServices(Int.MAX_VALUE)
            .any { it.process == "$packageName:remote" && it.foreground }
    }
}

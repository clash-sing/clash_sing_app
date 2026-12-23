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
 * 跑在单独的进程（:update）里，做完就结束进程，内存马上还给系统。
 */
class SubscriptionUpdateJob : JobService() {
    companion object {
        const val CHANNEL = "com.cs.clash_sing_app/subscription_update"
        private const val JOB_ID = 7101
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

        /**
         * 界面到前台了：取消任务，正在更新的也结束掉，之后由界面更新。不让两个进程同时更新同一批订阅、
         * 写同一个数据库。
         */
        fun yieldToUi(context: Context) {
            context.getSystemService(JobScheduler::class.java).cancel(JOB_ID)
            context.getSystemService(ActivityManager::class.java).runningAppProcesses
                ?.find { it.processName == "${context.packageName}:update" }
                ?.let { Process.killProcess(it.pid) }
        }
    }

    private var engine: FlutterEngine? = null
    private var finished = false
    private var nextDelayMs: Long? = null

    override fun onStartJob(params: JobParameters): Boolean {
        // 没连着就不更新，也不再排：下次离开 App 前台时会重新排
        if (!isKernelRunning()) return false
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext)
        this.engine = engine
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "finish") {
                finished = true
                nextDelayMs = (call.arguments as Number?)?.toLong()
                result.success(null)
                jobFinished(params, false)
            } else {
                result.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(), DART_LIBRARY, "backgroundSubscriptionUpdate"
            )
        )
        return true
    }

    // 系统中途叫停（断网、超时）：让系统过一会儿再跑一次
    override fun onStopJob(params: JobParameters): Boolean = !finished

    override fun onDestroy() {
        super.onDestroy()
        // 任务已经结束才排下一次：编号相同，在运行时排会把自己停掉
        nextDelayMs?.let { schedule(this, it) }
        Process.killProcess(Process.myPid())
    }

    // 内核在 :remote 进程里以前台服务运行；没连着时那个进程可能还在，但不是前台服务
    private fun isKernelRunning(): Boolean {
        @Suppress("DEPRECATION") // 对自己的服务仍然有效
        return getSystemService(ActivityManager::class.java)
            .getRunningServices(Int.MAX_VALUE)
            .any { it.process == "$packageName:remote" && it.foreground }
    }
}

import 'dart:async';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show FlutterSingBox;
import 'package:mmkv/mmkv.dart';

/// 安卓：界面进程不在、VPN 还连着时，由系统任务更新到期的订阅。
///
/// 平时由界面进程里的 [SubscriptionAutoUpdater] 更新。界面进程被系统回收、或被冻结以后它就停了，
/// 所以离开前台时把下一次更新的时间交给系统任务（SubscriptionUpdateJob.kt）。到时间后，任务在单独的
/// 进程里起一个没有界面的 Flutter 引擎，从 [backgroundSubscriptionUpdate] 进来，走同一套更新代码，
/// 做完就结束进程。

const _channel = MethodChannel(subscriptionUpdateChannel);

/// 任务排在到期之后这么久：界面进程还在运行时，它先更新完，再把任务改到下一次。
const _uiFirst = Duration(minutes: 3);

/// 后台更新失败以后隔多久再试。比界面里的 5 分钟长：每次都要起一个引擎。
const _failureBackoff = Duration(minutes: 30);

/// 下载被中断：界面要用，或系统叫停了任务。
class BackgroundUpdateStopped implements Exception {
  const BackgroundUpdateStopped();
}

/// 排下一次后台更新；[next] 为 null 时取消。
Future<void> scheduleBackgroundUpdate(DateTime? next, {DateTime? now}) async {
  try {
    await _channel.invokeMethod<void>('schedule', _delayMs(next, now ?? DateTime.now()));
  } catch (e) {
    AppLogger.w('排后台更新任务失败', tag: 'BackgroundUpdate', error: e);
  }
}

int? _delayMs(DateTime? next, DateTime now) =>
    next == null ? null : (next.difference(now) + _uiFirst).inMilliseconds;

/// 更新到期的订阅；选中订阅的内容变了时，等新配置写好。返回下一次该更新的时间。
///
/// 不让内核重载：重载要先关隧道，这时流量走直连，新内容启动不了或一直在等规则集下载时更久，
/// 而用户不在看。旧的连接接着用，下次打开 App 时用上新内容，见 [catchUpWithBackground]。
///
/// [stop] 出错表示要停下：只中断下载，已经下载完的照常写完，不留下写到一半的东西。
@visibleForTesting
Future<DateTime?> updateDueInBackground(SubscriptionAutoUpdater updater, {Completer<Never>? stop}) async {
  final items = sl<SubscriptionItemCubit>();
  if (stop != null) {
    final fetch = items.fetcher;
    items.fetcher = (profile) => stop.isCompleted ? stop.future : Future.any([fetch(profile), stop.future]);
  }
  items.beforeSelectedChange = () => SettingsStorage().backgroundUpdateUnapplied = true;
  await updater.checkDue();
  await items.applied;
  return updater.nextUpdateAt();
}

/// 后台写进的新内容内核还没有用上时，让它用上。界面不在前台时先不做，留到回来以后；
/// 合并配置要等一会儿，这期间退到后台的也一样。
///
/// 只看订阅内容变没变不够：后台更新时新内容已经写进订阅文件，再下载一次也是「没变」，不会再合并、重载。
/// 后台更新可能在合并配置之前被打断，所以这里总是再合并一次。
Future<void> _applyToKernel() async {
  final settings = SettingsStorage();
  if (!settings.backgroundUpdateUnapplied) return;
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
  await MergeSingboxConfig.merge();
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
  // 直接调插件：App 刚启动时还没收到内核的状态，VpnBloc 是「未连接」，不会自己要求重载。
  // 内核停着时会报错，不用管：下次连接读的就是新配置
  try {
    await sl<FlutterSingBox>().serviceReload();
  } catch (e) {
    AppLogger.w('后台更新订阅后重载内核失败', tag: 'BackgroundUpdate', error: e);
  }
  settings.backgroundUpdateUnapplied = false;
}

/// 等更新进程退出：App 到前台时已经通知它停下（MainActivity），它写完手上的内容才退出。
/// 界面启动、回到前台后的自动更新都在这之后才用数据库和配置文件，不和它同时读写。
/// 用户刚回来就手动更新的不等。没有在更新时马上返回。
Future<void> waitForBackgroundUpdate() async {
  try {
    await _channel.invokeMethod<void>('waitForUpdateToStop');
  } catch (e) {
    AppLogger.w('等后台更新停下失败', tag: 'BackgroundUpdate', error: e);
  }
}

/// 界面进程启动、回到前台时，以及在后台有订阅到期时调用：重新读后台更新过的订阅，让内核用上新内容。
/// 没有用上时照样重读条目，异常照旧抛出。
Future<void> catchUpWithBackground() async {
  await waitForBackgroundUpdate();
  await sl<ProfileRepository>().refresh();
  try {
    await _applyToKernel();
  } finally {
    await sl<SubscriptionItemCubit>().reloadChanged();
  }
}

/// 系统任务的入口。无论成败都要回报 finish，任务才会结束；带上下一次的时间。
@pragma('vm:entry-point')
Future<void> backgroundSubscriptionUpdate() async {
  AppLogger.muteDebugPrint();
  WidgetsFlutterBinding.ensureInitialized();
  DateTime? next = DateTime.now().add(_failureBackoff);
  final stop = Completer<Never>();
  stop.future.ignore();
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'stop' && !stop.isCompleted) stop.completeError(const BackgroundUpdateStopped());
  });
  try {
    initDependencies();
    await MMKV.initialize();
    await sl<ProfileRepository>().ready;
    await sl<AppendRuleRepository>().ready;
    // 这里不重启内核，不用把当前订阅放到最后
    final updater = SubscriptionAutoUpdater(failureBackoff: _failureBackoff, last: () => null);
    next = await updateDueInBackground(updater, stop: stop);
  } catch (e, s) {
    AppLogger.e('后台更新订阅失败', tag: 'BackgroundUpdate', error: e, stackTrace: s);
  }
  // 原生侧收到 finish 就结束这个进程：先把数据库关好
  try {
    await sl<AppDatabase>().close();
  } catch (e) {
    AppLogger.w('后台更新后关闭数据库失败', tag: 'BackgroundUpdate', error: e);
  }
  await _channel.invokeMethod<void>('finish', _delayMs(next, DateTime.now()));
}

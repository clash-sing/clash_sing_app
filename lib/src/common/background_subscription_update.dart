import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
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

/// 更新到期的订阅；选中订阅的内容变了时，等新配置写好再让内核重载。返回下一次该更新的时间。
///
/// 选中的放到最后更新，更新完马上重载：任务随时可能被叫停，漏掉重载的话，下一次更新时内容没变，
/// 不会再重载，内核就一直用旧节点。重载时网络会断一下，这时也没有别的订阅在下载。
@visibleForTesting
Future<DateTime?> updateDueInBackground(SubscriptionAutoUpdater updater) async {
  await updater.checkDue(last: sl<ProfileRepository>().selectedProfileId);
  if (await sl<SubscriptionItemCubit>().applied) {
    // 这里收不到内核的状态，VpnBloc 一直是「未连接」，不会自己要求重载。内核刚好停了时会报错，不用管
    try {
      await sl<FlutterSingBox>().serviceReload();
    } catch (e) {
      AppLogger.w('后台更新订阅后重载内核失败', tag: 'BackgroundUpdate', error: e);
    }
  }
  return updater.nextUpdateAt();
}

/// 系统任务的入口。无论成败都要回报 finish，任务才会结束；带上下一次的时间。
@pragma('vm:entry-point')
Future<void> backgroundSubscriptionUpdate() async {
  WidgetsFlutterBinding.ensureInitialized();
  DateTime? next = DateTime.now().add(_failureBackoff);
  try {
    initDependencies();
    await MMKV.initialize();
    await sl<ProfileRepository>().ready;
    await sl<AppendRuleRepository>().ready;
    next = await updateDueInBackground(SubscriptionAutoUpdater(failureBackoff: _failureBackoff));
  } catch (e, s) {
    AppLogger.e('后台更新订阅失败', tag: 'BackgroundUpdate', error: e, stackTrace: s);
  }
  await _channel.invokeMethod<void>('finish', _delayMs(next, DateTime.now()));
}

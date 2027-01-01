import 'dart:async';

import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/home/helper_update_gate.dart';
import 'package:clash_sing_app/src/ui/home/kernel_files_gate.dart';
import 'package:clash_sing_app/src/ui/home/service_running_gate.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 首页发起连接：依次走完前置门，再向 [VpnBloc] 发启动事件。
///
/// 前置门的顺序与成败处理和改动前的首页连接按钮一致，每一步之后都检查 context 是否还在。
///
/// [beforePrompt] 在前置门要弹对话框之前调用：从托盘发起连接时用它把窗口叫出来。
/// 前置检查还在走的时候（可能开着对话框、在等订阅更新）又来一次：不再走第二遍。
/// 托盘、侧栏、快捷键都从这里进；这一段里内核的状态还是「已停止」，挡不住重复的请求。
bool _connecting = false;

/// 一次连接请求从被接受到内核有反应的这一段。
///
/// 前置检查（等订阅更新最多八秒）走完之前内核的状态还是「已停止」。界面只跟内核的状态
/// 的话，这一段仍然写「未连接」，看不出已经在连。界面用 [withPreparing] 把这一段也算成连接中。
final ValueNotifier<bool> connectPreparing = ValueNotifier(false);

/// 这一次请求在内核有反应之前被取消了：没有发出启动请求的不再发，已经发出的等服务有反应就停。
bool _abandoned = false;

/// 这一次的启动请求是否已经发出去。
bool _sent = false;

/// 最近一次接受连接请求的时刻。
DateTime? _requestedAt;

/// 这一次请求最近是从哪个入口发起的（鼠标操作的平台上侧栏、主页、托盘都能发起）。
/// 前置检查里取消以后可以换一个入口再连：检查走完时看的是它还在不在，启动请求也从它发。
BuildContext? _requestContext;

/// 订阅新鲜度那一道前置检查：测试里可以换。
@visibleForTesting
Future<void> Function() freshGate = ensureSubscriptionFresh;

/// 把选着的节点写进内核要用的配置：测试里可以换。
@visibleForTesting
Future<void> Function() writeSelected = MergeSingboxConfig.refreshSelected;

/// 把「请求已接受、内核还没有反应」的这一段也算成连接中。
ConnectionPhase withPreparing(ConnectionPhase phase) =>
    connectPreparing.value &&
        (phase == ConnectionPhase.idle || phase == ConnectionPhase.failed)
    ? ConnectionPhase.connecting
    : phase;

/// 最近一次把启动请求发出去的时刻。
DateTime? _startSentAt;

/// 取时刻的函数：测试里可以换。
@visibleForTesting
DateTime Function() connectClock = DateTime.now;

/// 发出启动请求后的这一小段不接取消。
///
/// 「连接」一发出去，同一个位置的控件就换成「取消」：双击的第二下会落在它上面，变成
/// 「连接后立刻取消」。只挡这一小段；一直按住回车不放的重复键挡不住。
const _cancelGuard = Duration(milliseconds: 600);

/// 取消正在进行的这一次连接。
void requestCancelConnect(BuildContext context) {
  bool guarded(DateTime? from) {
    if (from == null) return false;
    final since = connectClock().difference(from);
    return !since.isNegative && since < _cancelGuard;
  }

  // 还在前置检查里：启动请求没有发出去，内核没有东西可停。记下来，检查走完不再发
  if (connectPreparing.value && !_sent) {
    if (guarded(_requestedAt)) return;
    _abandoned = true;
    connectPreparing.value = false;
    return;
  }
  if (guarded(_startSentAt)) return;
  // 启动请求发出去了、服务的进程还没有起来（安卓）：这时发停止没有人收。记下来，服务一有反应就停
  if (!isDesktopPlatform && connectPreparing.value && context.read<VpnBloc>().state.proxyState is ProxyStopped) {
    _abandoned = true;
    connectPreparing.value = false;
    return;
  }
  requestDisconnect(context);
}

Future<void> requestConnect(BuildContext context, {Future<void> Function()? beforePrompt}) async {
  if (_connecting) {
    // 取消过、原来那一次还没有走完时又来一次：接着原来那一次走，不再走第二遍检查
    if (_abandoned) {
      _abandoned = false;
      _requestedAt = connectClock();
      _requestContext = context;
      connectPreparing.value = true;
    }
    return;
  }
  _connecting = true;
  _abandoned = false;
  _sent = false;
  _requestedAt = connectClock();
  _requestContext = context;
  connectPreparing.value = true;
  try {
    final bloc = context.read<VpnBloc>();
    final sent = await _runConnect(context, beforePrompt: beforePrompt);
    // 请求发出去到状态有反应（变成「连接中」，或者报了错）之间还有一小段：这一段里也不接第二次。
    // 没有发出请求就不等；一直没有反应也有个上限
    if (sent) {
      await _awaitReaction(bloc);
      if (_abandoned && bloc.state.proxyState is! ProxyStopped) bloc.add(const VpnStopRequested());
    }
  } finally {
    _connecting = false;
    _abandoned = false;
    _sent = false;
    _requestContext = null;
    connectPreparing.value = false;
  }
}

/// 等连接状态对这一次请求有反应。到时或者有反应了都收掉订阅，不留着。
Future<void> _awaitReaction(VpnBloc bloc) async {
  if (bloc.state.proxyState is! ProxyStopped) return;
  final done = Completer<void>();
  final sub = bloc.stream.listen((s) {
    // 只认连接失败本身的报错：上一次失败留下的记录、别的命令（例如切出站模式）的报错都不算
    if ((s.proxyState is! ProxyStopped || s.errorIsFailure) && !done.isCompleted) done.complete();
  });
  // 安卓第一次连接时系统要问一次授权，人看完、点完之前没有反应：多等一会儿，不在授权框后面变回「未连接」
  final timer = Timer(Duration(seconds: isDesktopPlatform ? 3 : 15), () {
    if (!done.isCompleted) done.complete();
  });
  try {
    await done.future;
  } finally {
    timer.cancel();
    // 不等它：退订什么时候完成由流决定，这里只要不再收事件
    unawaited(sub.cancel());
  }
}

Future<bool> _runConnect(BuildContext context, {Future<void> Function()? beforePrompt}) async {
  // 看最近一次发起这次请求的入口。检查途中转了屏幕、窗口跨过断点时，入口所在的那一套界面
  // 整个换掉了，请求还算数：改从 App 的导航器发
  BuildContext? entry() {
    final from = _requestContext;
    return from != null && from.mounted ? from : navigatorKey.currentContext;
  }

  bool gone() => !(entry()?.mounted ?? false);
  await notificationPermissionChecker(context);
  if (gone() || _abandoned) return false;
  // 前置检查期间可能换了发起入口：本地网络权限用当前入口的 context 申请
  final BuildContext? entryContext = entry();
  if (entryContext == null || !entryContext.mounted) return false;
  // Android 17 起本地网络权限也在连接前申请：不申请时 direct 出站拨局域网地址
  // 会被系统拦下（握手超时）。返回值不接，拒绝也照常连接
  await localNetworkPermissionChecker(entryContext);
  if (gone() || _abandoned) return false;
  final kernelReady = await ensureKernelFiles();
  if (gone() || _abandoned) return false;
  // 内核文件写不成时照样发出请求：VpnBloc 会拒绝，并把原因写成连接失败
  if (kernelReady) {
    // helper 更新前置门：命中待生效更新则引导 UAC 重启服务，
    // 成败都放行继续连接（详见 helper_update_gate.dart）
    await ensureHelperUpdated(beforePrompt: beforePrompt);
    if (gone() || _abandoned) return false;
    // 服务运行前置门：服务被手动停止（如经 services.msc）则
    // 引导 UAC 重新启动，没有检测到服务则问装不装，成败都放行继续连接
    // （详见 service_running_gate.dart）
    await ensureServiceRunning(beforePrompt: beforePrompt);
    if (gone() || _abandoned) return false;
    // 订阅新鲜度门：选中订阅已过期则先更新，最多等 8 秒，成败都继续连接
    await freshGate();
    if (gone() || _abandoned) return false;
    try {
      await writeSelected();
    } catch (error) {
      AppLogger.w('写入选着的节点失败，用原来的配置连接', tag: 'HomeConnect', error: error);
    }
    if (gone() || _abandoned) return false;
  }
  _sent = true;
  _startSentAt = connectClock();
  entry()!.read<VpnBloc>().add(const VpnStartRequested());
  return true;
}

/// 首页发起断开。
void requestDisconnect(BuildContext context) {
  context.read<VpnBloc>().add(const VpnStopRequested());
}

/// 连接状态从 [previous] 变到 [current] 之后，出口 IP 是否变了、需要重新获取。
///
/// 连上之后出口是节点，断开之后出口回到本机网络；连接中、断开中还没有定下来，不取。
bool exitIpChanged(ProxyState previous, ProxyState current) {
  if (previous.runtimeType == current.runtimeType) return false;
  return current is ProxyStarted || current is ProxyStopped;
}

/// 连接中当前节点从 [previous] 换成了 [current]（手动换了节点，或自动选择组换了节点）之后，
/// 出口变了，要重新获取出口 IP。只比较节点名：延迟数字更新不算换节点。
///
/// 有一边没有节点（刚连上、断开、切成直连）不在这里取：连上和断开由 [exitIpChanged] 管，
/// 切换出站模式由主页对模式的监听管。
bool exitNodeChanged(String? previous, String? current) =>
    previous != null && current != null && previous != current;

/// 主页读数行里出口 IP 那一段文字。
///
/// 遮蔽（[hidden]）时只写 [hiddenLabel]：地址和国旗都不出现在屏幕上（国旗会露出出口在
/// 哪个国家），截图分享时不用再打码。
String exitIpText({required String? flag, required String? ip, required bool hidden, required String hiddenLabel}) =>
    hidden ? hiddenLabel : [if (flag != null && flag.isNotEmpty) flag, ip ?? '--'].join(' ');

/// 出口 IP 那颗胶囊里写什么，要不要变淡。
///
/// 加载中（含连接中、断开中）继续写上一次显示的地址 [lastShown] 并变淡，不换成「…」：
/// 换成「…」胶囊会一下子变窄，紧跟在后面的刷新键跟着跳走，拿到地址后再跳回来。
/// 从来没拿到过地址时才写「…」。
({String text, bool dim}) exitIpChip({
  required bool hidden,
  required bool loading,
  required bool failed,
  required String? flag,
  required String? ip,
  required String? lastShown,
  required String hiddenLabel,
  required String failedLabel,
}) {
  // 遮蔽了就一直写「已隐藏」，加载中、失败时也不换成别的，也不变淡
  if (hidden) return (text: hiddenLabel, dim: false);
  if (loading) return (text: lastShown ?? '…', dim: true);
  if (failed) return (text: failedLabel, dim: false);
  return (text: exitIpText(flag: flag, ip: ip, hidden: false, hiddenLabel: hiddenLabel), dim: false);
}

/// 出口 IP 那颗胶囊读给读屏的名称。只说内容；点了会怎样由点按提示说。
String exitIpSpoken(
  S l10n, {
  required bool hidden,
  required bool loading,
  required bool failed,
  String? flag,
  String? ip,
}) {
  if (hidden) return l10n.a11yExitIpHidden;
  if (loading) return l10n.a11yExitIpLoading;
  if (failed) return l10n.a11yExitIpFailed;
  if (ip == null || ip.isEmpty) return l10n.a11yExitIpUnknown;
  return l10n.a11yExitIp([if (flag != null && flag.isNotEmpty) flag, ip].join(' '));
}

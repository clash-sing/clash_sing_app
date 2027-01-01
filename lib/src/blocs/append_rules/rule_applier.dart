import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 让附加规则生效。规则页改一条就调一次 [request]。
///
/// - 改了规则：马上把它合并进配置文件，不碰内核。未连接时这就够了，下次连接用的就是新配置。
/// - 已连接（含正在启动、正在停止）时合并完，[pending] 为 true：规则页顶部出一条不会消失的
///   提示。重载内核会断开全部连接再连上，不能替用户决定什么时候断；用户点「重新连接」
///   （[reconnect]）才重载。用户自己断开后，[pending] 自动清掉。
/// - 「重新连接」：合并一次；合并完仍然连着才发重载命令。重载没有「完成」的通知，看连接
///   状态：有的平台（Android）是停下再启动，回到已连接才算生效；有的平台原地重载，状态
///   不变，发出命令后等 [reloadSettle]，没有收到报错就算生效。生效了才撤提示、才说「已生效」。
///
/// 合并是串行的：同一时间只跑一次，期间再来的改动并成「完成后再来一次」（两次合并同时写
/// 同一个配置文件，先开始的可能后写完，留下旧内容）。合并期间当前订阅换了，也再来一次：
/// 最后写下的要是当前订阅的配置。
///
/// 它比规则页的 Cubit 活得久：点完规则马上离开页面，这次改动仍然会处理。
class RuleApplier {
  RuleApplier({
    required this.profileCubit,
    this.vpnBloc,
    this.notify = true,
    this.reloadSettle = defaultReloadSettle,
    this.restartTimeout = defaultRestartTimeout,
    bool? restartsOnReload,
    Future<void> Function()? mergeOnly,
  }) : restartsOnReload = restartsOnReload ?? defaultTargetPlatform == TargetPlatform.android,
       _mergeOnly = mergeOnly ?? debugMergeOnly ?? MergeSingboxConfig.merge {
    _sub = vpnBloc?.stream.listen((s) {
      // 断开了：配置文件已经是新的，下次连接自然带上
      if (s.proxyState is ProxyStopped) pending.value = false;
    });
  }

  final ProfileCubit profileCubit;
  final VpnBloc? vpnBloc;

  /// 出错时是否弹提示条；点「重新连接」生效后是否弹提示条。
  final bool notify;

  /// 发出重载命令以后，连接状态一直没变（原地重载）时等多久，没有收到报错才当作重载成功。
  final Duration reloadSettle;
  static const Duration defaultReloadSettle = Duration(seconds: 2);

  /// 重载是停下再启动时，最多等多久回到已连接。过了还没回来，不当作生效。
  final Duration restartTimeout;
  static const Duration defaultRestartTimeout = Duration(seconds: 30);

  /// 这个平台的重载是不是一定停下再启动（Android）。是的话不走「状态没变就算生效」那条：
  /// 第一个状态来得晚也要等到回到已连接。
  final bool restartsOnReload;

  /// 最近一次「重新连接」发出的重载有没有生效。还没发过是 null。
  bool? lastReloadApplied;

  /// 只合并配置、不重载内核。
  final Future<void> Function() _mergeOnly;

  /// 测试用：设了以后，新建的实例默认用它来合并配置（页面测试里实例由 [of] 创建，传不进参数）。
  @visibleForTesting
  static Future<void> Function()? debugMergeOnly;

  // 和 ProfileCubit 同寿命（整个 App），不取消
  // ignore: unused_field
  StreamSubscription<VpnState>? _sub;

  static final _shared = Expando<RuleApplier>();

  /// 同一个 [ProfileCubit] 共用一个，这样跨页面也是串行的，「待生效」也跨页面保留。
  static RuleApplier of(ProfileCubit profileCubit, VpnBloc? vpnBloc) =>
      _shared[profileCubit] ??= RuleApplier(profileCubit: profileCubit, vpnBloc: vpnBloc);

  /// 有改动已经写进配置，但内核还在用旧配置：要重新连接才生效。
  final ValueNotifier<bool> pending = ValueNotifier(false);

  /// 正在跑的那一轮（合并，可能还有重载和等确认）。没有在跑时为 null。
  Future<void>? _running;

  /// 这一轮跑完以后要不要再合并一次（期间又改了规则）。
  bool _again = false;

  /// 正在跑的这一轮里有没有「重新连接」。
  bool _reloadWanted = false;

  /// 内核已经由别处重载过（换订阅、订阅更新到的内容变了、改设置都会合并配置并重载）：配置里的规则
  /// 已经在用，「待生效」撤掉，不再让人多断一次全部连接。
  void reloadedElsewhere() => pending.value = false;

  /// 规则改了：合并进配置文件。
  void request() {
    if (_running != null) {
      _again = true;
      return;
    }
    _start();
  }

  /// 用户点了「重新连接」：合并配置并重载内核。上一次「重新连接」还没结束（合并中，或在等
  /// 内核确认）时再点不发第二次重载，返回同一个结果。
  Future<void> reconnect() {
    final running = _running;
    if (running != null) {
      if (_reloadWanted) return running;
      // 一次只合并的还在跑：等它完，再来一轮带重载的
      return running.then((_) => reconnect());
    }
    _reloadWanted = true;
    return _start();
  }

  bool get _started => vpnBloc?.state.proxyState is ProxyStarted;
  bool get _stopped => vpnBloc == null || vpnBloc!.state.proxyState is ProxyStopped;

  Future<void> _start() {
    final run = _run().whenComplete(() {
      _running = null;
      _reloadWanted = false;
      // 这一轮的后半段（等内核确认）里又改了规则：那一次还没合并，补上
      if (_again) {
        _again = false;
        _start();
      }
    });
    _running = run;
    return run;
  }

  Future<void> _run() async {
    try {
      // 合并：期间又改了规则、或者当前订阅换了，就再来一次
      while (true) {
        _again = false;
        final id = profileCubit.state.profileId;
        if (id <= 0) return;
        await _mergeOnly();
        if (!_again && profileCubit.state.profileId == id) break;
      }
      if (!_reloadWanted || !_started) {
        // 只合并；或者点了「重新连接」但这时没连着（正在启动、停止，或已经断开）：
        // 没有东西可重载。还没停的话提示留着，等连上以后再点
        pending.value = !_stopped;
        return;
      }
      vpnBloc!.add(const VpnReloadRequested());
      final applied = await _reloadApplied();
      lastReloadApplied = applied;
      if (applied) {
        pending.value = false;
        if (notify) _toast((l10n) => l10n.applyAppendRulesToast, error: false);
      } else {
        // 内核报了错，或者停下以后没有再启动起来：不说已生效。还没停的话提示留着
        // （错误本身由全局的错误提示显示）；已经停了，下次连接用的就是新配置
        pending.value = !_stopped;
      }
    } catch (e, s) {
      AppLogger.w('附加规则生效失败', tag: 'RuleApplier', error: e, stackTrace: s);
      // 合并没成功：改动还没进配置。连着的话提示留着
      pending.value = pending.value || !_stopped;
      if (notify) _toast((l10n) => l10n.rulesApplyFailed(e.toString()), error: true, fallback: e.toString());
    }
  }

  /// 发出重载命令以后，这次重载有没有生效。结束时不再监听。
  ///
  /// - 收到新的报错：没有生效。
  /// - 连接状态离开过「已连接」（停下再启动）：回到「已连接」才算生效；
  ///   [restartTimeout] 之内没回来，不算。
  /// - 连接状态一直没变（原地重载）：[reloadSettle] 之内没有报错，算生效。
  Future<bool> _reloadApplied() {
    final bloc = vpnBloc!;
    final errorBefore = bloc.state.error;
    final done = Completer<bool>();
    var left = false;
    late final StreamSubscription<VpnState> sub;
    late final Timer settleTimer;
    late final Timer restartTimer;
    void finish(bool applied) {
      if (done.isCompleted) return;
      settleTimer.cancel();
      restartTimer.cancel();
      sub.cancel();
      done.complete(applied);
    }

    settleTimer = Timer(reloadSettle, () {
      if (!left && !restartsOnReload) finish(true);
    });
    restartTimer = Timer(restartTimeout, () => finish(false));
    sub = bloc.stream.listen(
      (s) {
        if (s.error != null && !identical(s.error, errorBefore)) return finish(false);
        if (s.proxyState is! ProxyStarted) {
          left = true;
        } else if (left) {
          finish(true);
        }
      },
      onDone: () => finish(false),
    );
    return done.future;
  }

  void _toast(String Function(S l10n) text, {required bool error, String? fallback}) {
    final context = SnackBarUtil.messengerContext;
    final message = context != null ? text(S.of(context)) : fallback;
    if (message == null) return;
    error ? SnackBarUtil.showError(message) : SnackBarUtil.show(message);
  }
}

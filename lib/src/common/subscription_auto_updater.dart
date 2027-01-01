import 'dart:async';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 订阅是否到期需要自动更新。
///
/// - 周期为空 = 未启用自动更新；
/// - 本地文件订阅（file URI / Windows 盘符路径）不参与；
/// - 周期小于 15 分钟按 15 分钟兜底（防历史/异常数据高频抓取）；
/// - [ProfileEntry.lastUpdated] 为空 = 从未成功更新，立即到期；
/// - 到达周期边界（等号）即到期。
bool isProfileDue(ProfileEntry p, DateTime now) {
  final interval = p.autoUpdateInterval;
  if (interval == null) return false;
  if (_isLocalFile(p.url)) return false;
  final last = p.lastUpdated;
  if (last == null) return true;
  return !now.isBefore(last.add(Duration(minutes: _effectiveInterval(interval))));
}

int _effectiveInterval(int minutes) => minutes < 15 ? 15 : minutes;

/// URL 是否为本地文件订阅；无法解析的 URL 视为非本地（交由周期判定）。
bool _isLocalFile(String url) {
  try {
    return ProfileService.parseSubscribeLink(url).isScheme('file');
  } catch (_) {
    return false;
  }
}

/// 订阅同步回调：成功 true，失败 false，不向调用方抛出。
typedef ProfileSync = Future<bool> Function(int profileId, {bool silent});

/// 订阅自动更新调度器：周期轮询 + 回前台补齐 + 失败退避 + 在途去重。
///
/// 依赖（时钟 / 订阅列表 / 同步回调）均可注入，测试完全不碰 DB 与网络；
/// 生产默认实现经 `sl` 在**调用时**取，避免与初始化顺序耦合。
class SubscriptionAutoUpdater with WidgetsBindingObserver {
  SubscriptionAutoUpdater({
    DateTime Function()? now,
    List<ProfileEntry> Function()? profiles,
    int? Function()? last,
    ProfileSync? syncProfile,
    this.tick = const Duration(seconds: 60),
    this.failureBackoff = const Duration(minutes: 5),
    this.initialDelay = const Duration(seconds: 10),
    this.scheduleNext,
    this.catchUp,
  })  : _now = now ?? DateTime.now,
        _profiles = profiles ?? (() => sl<ProfileRepository>().getProfiles()),
        _last = last ??
            (() => sl<VpnBloc>().state.kernelActive ? sl<ProfileRepository>().selectedProfileId : null),
        _syncProfile = syncProfile ??
            ((id, {silent = true}) =>
                sl<SubscriptionItemCubit>().sync(id, silent: silent));

  final DateTime Function() _now;
  final List<ProfileEntry> Function() _profiles;

  /// 放到最后更新的订阅：连着时是当前订阅。它的新内容会让内核重启，正在下载的另一个会中断。
  final int? Function() _last;
  final ProfileSync _syncProfile;

  /// 轮询周期。
  final Duration tick;

  /// 失败后的退避时长（仅存内存，重启后最多多试一次）。
  final Duration failureBackoff;

  /// 启动后首次检查的延迟（与首帧后的版本检查错开，避免启动峰值叠加）。
  final Duration initialDelay;

  /// 把下一次更新的时间交给系统任务（安卓：界面进程不在时由它更新，见 background_subscription_update.dart）；
  /// null = 没有开自动更新的订阅。离开前台时（或启动调度时已经在后台）交一次，在后台每次更新以后再交一次。
  final void Function(DateTime? next)? scheduleNext;

  /// 读后台更新的结果（安卓：后台更新是另一个进程做的）。启动调度时、回到前台时各调用一次，
  /// 在后台检查发现有到期的订阅时也调用；读完才判定到期，后台刚更新过的不再下载一次。
  final Future<void> Function()? catchUp;
  Future<void> _caughtUp = Future<void>.value();

  /// 在途同步表：同一订阅的自动检查与连接前检查共享同一 future。
  final Map<int, Future<bool>> _inFlight = {};

  /// 退避表：profileId -> 可再次自动尝试的时间点。
  final Map<int, DateTime> _retryAfter = {};

  Timer? _timer;
  Timer? _resumeTimer;
  bool _checking = false;
  bool _started = false;
  bool _inBackground = false;

  /// 启动调度：注册生命周期观察者、首帧后延迟补齐、开始周期轮询。幂等。
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _catchUp();
    // 冷启动后马上回到主屏幕时，进入后台发生在注册观察者以前，不会再通知
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      didChangeAppLifecycleState(AppLifecycleState.paused);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(initialDelay, () {
        if (_started) unawaited(checkDue());
      });
    });
    _timer = Timer.periodic(tick, (_) => unawaited(checkDue()));
  }

  /// 停止调度：取消定时器并移除观察者（测试与未来退出流程使用）。
  void stop() {
    _started = false;
    _timer?.cancel();
    _timer = null;
    _resumeTimer?.cancel();
    _resumeTimer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  /// 下一次该更新的时间：各订阅到期时间里最早的，已经到期的算现在，刚失败过的等退避期过后。
  /// 没有开自动更新的订阅时为 null。
  DateTime? nextUpdateAt() {
    final now = _now();
    DateTime? next;
    for (final p in _profiles()) {
      final interval = p.autoUpdateInterval;
      if (interval == null || _isLocalFile(p.url)) continue;
      var at = p.lastUpdated?.add(Duration(minutes: _effectiveInterval(interval))) ?? now;
      final retryAfter = _retryAfter[p.id];
      if (retryAfter != null && retryAfter.isAfter(at)) at = retryAfter;
      if (at.isBefore(now)) at = now;
      if (next == null || at.isBefore(next)) next = at;
    }
    return next;
  }

  void _catchUp() {
    final catchUp = this.catchUp;
    if (catchUp == null) return;
    // 排着做：启动和回到前台可能挨得很近，不让被打断的更新补做两次
    _caughtUp = _caughtUp.then((_) => catchUp()).catchError((Object e) {
      AppLogger.w('读后台更新的结果失败', tag: 'SubscriptionAutoUpdater', error: e);
    });
  }

  void _handOver() {
    final scheduleNext = this.scheduleNext;
    if (scheduleNext == null) return;
    try {
      scheduleNext(nextUpdateAt());
    } catch (e) {
      AppLogger.w('排后台更新任务失败', tag: 'SubscriptionAutoUpdater', error: e);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _inBackground = true;
      _handOver();
    }
    // 回前台补齐后台期间被 Doze 延迟或暂停的周期；2 秒防抖避免频繁切换抖动
    if (state != AppLifecycleState.resumed) return;
    _inBackground = false;
    _catchUp();
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 2), () {
      unawaited(checkDue());
    });
  }

  /// 自动检查：受退避约束，串行更新全部到期订阅；绝不向调用方抛出。
  Future<void> checkDue() async {
    // 上一轮尚未结束时直接返回（网络慢时一轮可能超过轮询周期）
    if (_checking) return;
    _checking = true;
    try {
      await _caughtUp;
      var candidates = _dueProfiles();
      // 界面进程解冻后，这里可能比「回到前台」的通知先执行：先读后台更新的结果再判定
      if (_inBackground && catchUp != null && candidates.isNotEmpty) {
        _catchUp();
        await _caughtUp;
        candidates = _dueProfiles();
      }
      // 最旧的先更新（null = 从未更新，排最前）
      candidates.sort((a, b) {
        final aLast = a.lastUpdated;
        final bLast = b.lastUpdated;
        if (aLast == null && bLast == null) return 0;
        if (aLast == null) return -1;
        if (bLast == null) return 1;
        return aLast.compareTo(bLast);
      });
      if (candidates.length > 1) {
        final last = _last();
        candidates = [
          ...candidates.where((p) => p.id != last),
          ...candidates.where((p) => p.id == last),
        ];
      }
      // 串行执行：避免多个订阅同时抓取抢占带宽，与证书策略窗口天然串行一致
      for (final p in candidates) {
        // 等前面几个的时候，连接前可能已经更新过它
        if (!_dueProfiles().any((due) => due.id == p.id)) continue;
        await _update(p.id);
      }
      if (_inBackground && candidates.isNotEmpty) _handOver();
    } catch (e, stackTrace) {
      AppLogger.e(
        '自动更新检查异常',
        tag: 'SubscriptionAutoUpdater',
        error: e,
        stackTrace: stackTrace,
      );
    } finally {
      _checking = false;
    }
  }

  /// 现在该自动更新的订阅：已到期、不在退避期、没有在途的更新。
  List<ProfileEntry> _dueProfiles() {
    final now = _now();
    final due = <ProfileEntry>[];
    for (final p in _profiles()) {
      // 单个订阅的判定异常按「不参与本轮」处理，不影响其余订阅
      try {
        if (!isProfileDue(p, now)) continue;
        final retryAfter = _retryAfter[p.id];
        if (retryAfter != null && now.isBefore(retryAfter)) continue;
        if (_inFlight.containsKey(p.id)) continue;
        due.add(p);
      } catch (e) {
        AppLogger.w(
          '自动更新到期判定失败: profile=${p.id}',
          tag: 'SubscriptionAutoUpdater',
          error: e,
        );
      }
    }
    return due;
  }

  /// 立即更新（连接前置门用）：忽略退避，但仍在途去重并记录成败与退避。
  Future<bool> updateNow(int profileId) => _update(profileId);

  /// 用内部时钟判定订阅是否到期。
  bool isDue(ProfileEntry p) => isProfileDue(p, _now());

  /// 同一订阅在途时返回现有 future，底层只执行一次。
  Future<bool> _update(int profileId) {
    final existing = _inFlight[profileId];
    if (existing != null) return existing;
    // 必须用块体丢弃 remove 的返回值：它即本在途 future 自身，
    // whenComplete 会把返回的 future 当作待等待对象而自锁。
    final future = _runUpdate(profileId).whenComplete(() {
      _inFlight.remove(profileId);
    });
    _inFlight[profileId] = future;
    return future;
  }

  /// 执行一次同步并维护退避记录；始终返回 bool，不抛出。
  Future<bool> _runUpdate(int profileId) async {
    try {
      final ok = await _syncProfile(profileId, silent: true);
      if (ok) {
        _retryAfter.remove(profileId);
        AppLogger.i(
          '订阅自动更新成功: profile=$profileId',
          tag: 'SubscriptionAutoUpdater',
        );
        return true;
      }
      _retryAfter[profileId] = _now().add(failureBackoff);
      AppLogger.w(
        '订阅自动更新失败: profile=$profileId',
        tag: 'SubscriptionAutoUpdater',
      );
      return false;
    } catch (e, stackTrace) {
      _retryAfter[profileId] = _now().add(failureBackoff);
      AppLogger.e(
        '订阅自动更新异常: profile=$profileId',
        tag: 'SubscriptionAutoUpdater',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }
}

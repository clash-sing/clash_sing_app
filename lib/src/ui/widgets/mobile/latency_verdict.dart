import 'dart:async';

import 'package:flutter/foundation.dart';

/// 分清「没测过」和「测过但没结果」。
///
/// 内核（sing-box）测速失败时会删掉这个节点的测速记录，界面拿到的 `urlTestTime` 是 0，
/// 和从没测过的节点一样，都只能写「--」。节点全部失效时，用户点了测速，看到的还是一排「--」，
/// 分不出是没测还是测不通。
///
/// 所以界面自己记住「什么时候对哪一组发起了测速」：等内核最坏情况下也该测完了，这一组里
/// 仍然没有记录的节点，写「超时」。
///
/// 「超时」在这里的确切含义：手动测速时，经这个节点访问测试地址没有成功。它不等于「这个节点
/// 一定不能用」：测试地址被节点屏蔽、当时没有网络，结果也是这样。
///
/// 测试地址和时限：逐个节点测速时，用设置的地址（订阅 → 全局 → 默认），每个节点 15 秒。退回
/// 整组测速时，自动选择组用配置里的地址；手动选择组在 Android 上用内核默认的
/// （`https://www.gstatic.com/generate_204`），在 Windows 上用全局设置的。时限在 Android 上是
/// 每个节点 15 秒，在 Windows 上是整组一共 5 秒。
///
/// 判断不了的情况：测速命令没有被内核执行（例如正在重载）时，也会在等待之后写「超时」。
///
/// 逐个节点测速（`node_delay_test.dart`）时，每个节点有自己的结论：内核回答不通、或者到点
/// 没有回答的节点，由 [markNodeFailed] 马上记下，不用等上面的估算时间。
class LatencyVerdicts {
  LatencyVerdicts({this.settleOrder = const Duration(milliseconds: 1500)});

  /// 一轮逐个测速结束以后，再等多久才算测完（见 [testing]）：最后一批延迟推到界面要一点时间
  /// （Windows 每秒取一次分组状态，Android 上内核推送至少隔 250 毫秒）。
  final Duration settleOrder;

  /// 发起测速后等多久才下结论。
  ///
  /// 依据是 sing-box 1.14.4 的 `group.URLTestOutbounds`：一批最多同时测 10 个节点
  /// （`batch.WithConcurrencyNum(10)`），每个最多等 15 秒（`C.TCPTimeout`），嵌套分组里的节点
  /// 也排进同一个队列；失败的节点删掉测速记录。所以最坏情况（都不通）要
  /// `15 秒 × ⌈节点数 / 10⌉` 才测完。再多等 1 秒。等不够的话，还在排队的节点会被误写成「超时」。
  /// [nodeCount] 宁可估多：估多只是晚一点写「超时」，估少会写错。
  static Duration settleFor(int nodeCount) {
    final batches = nodeCount <= 0 ? 1 : (nodeCount + 9) ~/ 10;
    return Duration(seconds: 15 * batches + 1);
  }

  /// 结论保留多久（从能下结论的那一刻算起）。之后这一组又回到「不知道」。
  static const Duration keep = Duration(minutes: 10);

  /// 每一组：什么时候发起的、要等多久才能下结论。
  final Map<String, ({DateTime started, Duration settle})> _tests = {};

  /// 每一组排着的通知：到了能下结论的时候一次，结论到期的时候一次。
  final Map<String, List<Timer>> _timers = {};

  /// 到了能下结论、或者结论到期的时候加一：显示延迟的地方听它重画。
  final ValueNotifier<int> tick = ValueNotifier<int>(0);

  /// 逐个测速时测不通的节点：什么时候记下的，发起测速时内核里那条测速记录的时间（没有时为 0），
  /// 到期时撤下的通知。
  final Map<String, ({DateTime at, int recordTime, Timer expire})> _failedNodes = {};

  /// 正在进行的逐个测速有几轮。
  int _running = 0;

  /// 有没有逐个测速在进行：结果一个一个回来，节点列表这段时间不重排（见 `ProxiesOrder`）。
  bool get testing => _running > 0;

  /// 一轮逐个测速开始。每一次都要有一次对应的 [endRound]。
  void beginRound() => _running++;

  /// 一轮逐个测速结束。等过 [settleOrder]，没有别的轮次在进行时通知界面重排。
  void endRound() {
    Timer(settleOrder, () {
      _running--;
      if (_running == 0) tick.value++;
    });
  }

  Object? _scope;

  /// 这些结论属于谁。页面在 build 里传（订阅编号，是否已连接）：结论只属于「这一次连接 +
  /// 这个订阅」，其中任何一个变了就全部清掉——断开、重连、换订阅以后，不带着上一次的
  /// 「超时」（分组常常同名）。同一个值重复调用不做事。
  void useScope(Object? scope) {
    if (scope == _scope) return;
    _scope = scope;
    _tests.clear();
    for (final timers in _timers.values) {
      for (final t in timers) {
        t.cancel();
      }
    }
    _timers.clear();
    for (final f in _failedNodes.values) {
      f.expire.cancel();
    }
    _failedNodes.clear();
  }

  /// 逐个测速时 [node] 测不通：马上算「超时」，保留 [keep]。
  ///
  /// [recordTime] 是发起测速时内核里那条测速记录的时间，没有记录时为 0。内核到点没有回答时，
  /// 上一次测通的记录还没删：凭这个时间认出旧记录，不让它遮住「超时」（见 [timedOut]）。
  void markNodeFailed(String node, {int recordTime = 0, DateTime? now}) {
    _failedNodes.remove(node)?.expire.cancel();
    _failedNodes[node] = (
      at: now ?? DateTime.now(),
      recordTime: recordTime,
      expire: Timer(keep, () {
        _failedNodes.remove(node);
        tick.value++;
      }),
    );
    tick.value++;
  }

  /// 重新测 [nodes] 之前：撤下它们上一次的「超时」。
  void clearNodes(Iterable<String> nodes) {
    var changed = false;
    for (final node in nodes) {
      final f = _failedNodes.remove(node);
      if (f != null) {
        f.expire.cancel();
        changed = true;
      }
    }
    if (changed) tick.value++;
  }

  /// 对 [group] 发起了测速。[nodeCount] 是这次会被测到的节点数的上限（见 [settleFor]）。
  void markTested(String group, {int nodeCount = 1, DateTime? now, Duration? settleAfter}) {
    final settle = settleAfter ?? settleFor(nodeCount);
    _tests[group] = (started: now ?? DateTime.now(), settle: settle);
    for (final t in _timers.remove(group) ?? const <Timer>[]) {
      t.cancel();
    }
    _timers[group] = [
      Timer(settle, () => tick.value++),
      // 结论到期：记录撤掉，再通知一次，页面不停在「超时」上
      Timer(settle + keep, () {
        _tests.remove(group);
        _timers.remove(group);
        tick.value++;
      }),
    ];
    // 上一次的「超时」这一刻就不算数了：马上通知，不等新的结论
    tick.value++;
  }

  /// 撤下 [group] 上一次的整组估算和它排着的通知。再次发起测速时调用：估算只在真的退回
  /// 整组测速时才登记（[markTested]），上一次的「超时」这一刻就不算数了，马上通知。
  void clearTested(String group) {
    _tests.remove(group);
    for (final t in _timers.remove(group) ?? const <Timer>[]) {
      t.cancel();
    }
    tick.value++;
  }

  /// 逐个测速时 [node] 没有测通（内核回答不通，或者到点没有回答），之后也没有测通。
  /// 不看整组估算：那是按时间推算的，节点可能还在排队，或者没有测到。
  bool nodeFailed(String node, {required int urlTestTime, DateTime? now}) {
    final failed = _failedNodes[node];
    return failed != null &&
        (urlTestTime == 0 || urlTestTime == failed.recordTime) &&
        (now ?? DateTime.now()).difference(failed.at) < keep;
  }

  /// [group] 里这个节点是不是「测过但没有结果」。[urlTestTime] 是内核给的测速时间，0 表示没有记录。
  /// [node] 是显示的那个节点：逐个测速时它测不通，马上算超时，记录仍是发起测速时的那一条也算；
  /// 时间不同的记录是之后测通的，不算。整组估算只对没有记录的节点下结论。
  bool timedOut(String group, {required int urlTestTime, String? node, DateTime? now}) {
    if (node != null && nodeFailed(node, urlTestTime: urlTestTime, now: now)) return true;
    if (urlTestTime != 0) return false;
    final test = _tests[group];
    if (test == null) return false;
    final elapsed = (now ?? DateTime.now()).difference(test.started);
    return elapsed >= test.settle && elapsed < test.settle + keep;
  }
}

/// 全应用共用的一份。
final LatencyVerdicts latencyVerdicts = LatencyVerdicts();

/// 主页上那颗测速键在 [latencyVerdicts] 里用的名字（它测的是当前选的代理组，结论写在「当前节点」上）。
/// 主页测速的记录键：带上被测的代理组。换到别的代理组以后，不把这一组的「超时」算到那一组头上。
String homeLatencyKey(String? group) => '@home/${group ?? ''}';

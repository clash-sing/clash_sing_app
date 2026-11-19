import 'dart:async';

import 'package:clash_sing_app/src/blocs/append_rules/rule_applier.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
// fake_async 随 flutter_test 一起来（SDK 依赖），不单独声明
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _FakeProfileCubit extends ProfileCubit {
  _FakeProfileCubit({required super.vpnBloc, required super.initialProfileId});

  /// 当前订阅换成了 [id]（在别处换的）。
  void switchTo(int id) => emit(state.copyWith(profileId: id));
}

/// 记下收到的事件，不真的去动内核。
class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  final List<VpnEvent> events = [];
  int get reloads => events.whereType<VpnReloadRequested>().length;

  @override
  void add(VpnEvent event) => events.add(event);

  // ignore: invalid_use_of_visible_for_testing_member
  void push(ProxyState s) => emit(state.copyWith(proxyState: s));

  /// 内核报了一条命令出错（例如重载失败）。
  // ignore: invalid_use_of_visible_for_testing_member
  void pushError(Object e) => emit(state.copyWith(error: e));
}

void main() {
  late _FakeVpnBloc vpn;
  late _FakeProfileCubit pc;
  var merged = 0;
  Completer<void>? gate;
  var failNext = false;

  setUp(() {
    vpn = _FakeVpnBloc();
    pc = _FakeProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    merged = 0;
    gate = null;
    failNext = false;
  });
  tearDown(() {
    pc.close();
    vpn.close();
  });

  RuleApplier make({bool restarts = false}) => RuleApplier(
    profileCubit: pc,
    vpnBloc: vpn,
    notify: false,
    restartsOnReload: restarts,
    mergeOnly: () async {
      merged++;
      await gate?.future;
      if (failNext) {
        failNext = false;
        throw StateError('merge failed');
      }
    },
  );

  /// 放行卡着的那一次合并。
  void release() {
    final g = gate;
    gate = null;
    g?.complete();
  }

  void connect(FakeAsync async) {
    vpn.push(const ProxyStarted());
    async.flushMicrotasks();
  }

  const settle = RuleApplier.defaultReloadSettle;

  group('改了规则：马上合并配置，不重载内核', () {
    test('未连接：立即合并一次（不等一段时间），不留「待生效」', () {
      fakeAsync((async) {
        final applier = make();
        applier.request();
        async.flushMicrotasks();
        expect(merged, 1);
        expect(applier.pending.value, isFalse);
        expect(vpn.reloads, 0);
      });
    });

    test('上一次还没合并完又改了几条：等它完成后只再合并一次，不并发', () {
      fakeAsync((async) {
        gate = Completer<void>();
        final applier = make();
        applier.request();
        async.flushMicrotasks();
        applier.request();
        applier.request();
        applier.request();
        async.flushMicrotasks();
        expect(merged, 1, reason: '上一次还在进行，不并发开第二次');
        release();
        async.flushMicrotasks();
        expect(merged, 2);
      });
    });

    test('没有选中的订阅：什么都不做', () {
      fakeAsync((async) {
        pc.switchTo(0);
        final applier = make();
        applier.request();
        async.flushMicrotasks();
        expect(merged, 0);
      });
    });

    test('合并期间当前订阅换了：合并完再按新的当前订阅合并一次（最后写下的是当前订阅的配置）', () {
      fakeAsync((async) {
        gate = Completer<void>();
        final applier = make();
        applier.request();
        async.flushMicrotasks();
        pc.switchTo(2);
        release();
        async.flushMicrotasks();
        expect(merged, 2);
      });
    });

    test('已连接：只合并，不重载，标记「待生效」', () {
      fakeAsync((async) {
        final applier = make();
        connect(async);
        applier.request();
        async.flushMicrotasks();
        expect(merged, 1);
        expect(vpn.reloads, 0);
        expect(applier.pending.value, isTrue);
      });
    });

    test('内核正在启动或停止时：同样只合并并标记「待生效」', () {
      fakeAsync((async) {
        final applier = make();
        vpn.push(const ProxyStarting());
        async.flushMicrotasks();
        applier.request();
        async.flushMicrotasks();
        expect(vpn.reloads, 0);
        expect(applier.pending.value, isTrue);
      });
    });

    test('未连接时合并，合并期间连上了：不替用户重载，标记「待生效」', () {
      fakeAsync((async) {
        gate = Completer<void>();
        final applier = make();
        applier.request();
        async.flushMicrotasks();
        connect(async);
        release();
        async.elapse(const Duration(seconds: 5));
        expect(vpn.reloads, 0);
        expect(applier.pending.value, isTrue);
      });
    });

    test('合并期间用户断开了：合并完不标「待生效」', () {
      fakeAsync((async) {
        gate = Completer<void>();
        final applier = make();
        vpn.push(const ProxyStopping());
        async.flushMicrotasks();
        applier.request();
        async.flushMicrotasks();
        vpn.push(const ProxyStopped());
        async.flushMicrotasks();
        release();
        async.flushMicrotasks();
        expect(applier.pending.value, isFalse);
      });
    });

    test('待生效时用户自己断开了：下次连接用的就是新配置，「待生效」消失', () {
      fakeAsync((async) {
        final applier = make();
        connect(async);
        applier.request();
        async.flushMicrotasks();
        expect(applier.pending.value, isTrue);
        vpn.push(const ProxyStopped());
        async.flushMicrotasks();
        expect(applier.pending.value, isFalse);
      });
    });
  });

  group('点了「重新连接」', () {
    RuleApplier pendingApplier(FakeAsync async, {bool restarts = false}) {
      final applier = make(restarts: restarts);
      connect(async);
      applier.request();
      async.flushMicrotasks();
      expect(applier.pending.value, isTrue);
      return applier;
    }

    test('已连接：合并一次、发一次重载；内核确认之前提示不撤，确认时间过了才撤', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        applier.reconnect();
        async.flushMicrotasks();
        expect(merged, 2);
        expect(vpn.reloads, 1);
        expect(applier.pending.value, isTrue, reason: '内核还没确认，提示不能先撤');
        async.elapse(settle);
        expect(applier.pending.value, isFalse);
        expect(applier.lastReloadApplied, isTrue);
      });
    });

    test('重载是「停下再启动」的平台（Android）：内核回到已连接才算生效，这之前不说「已生效」', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        var done = false;
        applier.reconnect().then((_) => done = true);
        async.flushMicrotasks();
        expect(vpn.reloads, 1);
        vpn.push(const ProxyStopping());
        async.flushMicrotasks();
        vpn.push(const ProxyStopped());
        async.flushMicrotasks();
        vpn.push(const ProxyStarting());
        async.flushMicrotasks();
        // 启动得慢：过了「原地重载」的确认时间也不能算完
        async.elapse(settle + const Duration(seconds: 3));
        expect(done, isFalse, reason: '内核还在启动，不能当作已生效');
        vpn.push(const ProxyStarted());
        async.flushMicrotasks();
        expect(done, isTrue);
        expect(applier.pending.value, isFalse);
      });
    });

    test('重载一定是停下再启动的平台：第一个状态来得晚（过了原地重载的确认时间）也要等到回到已连接', () {
      fakeAsync((async) {
        final applier = pendingApplier(async, restarts: true);
        var done = false;
        applier.reconnect().then((_) => done = true);
        async.flushMicrotasks();
        async.elapse(settle + const Duration(milliseconds: 100));
        expect(done, isFalse, reason: '状态还没动，不能按原地重载算生效');
        vpn.push(const ProxyStopping());
        async.flushMicrotasks();
        vpn.push(const ProxyStarting());
        async.elapse(const Duration(seconds: 5));
        expect(done, isFalse);
        vpn.push(const ProxyStarted());
        async.flushMicrotasks();
        expect(done, isTrue);
        expect(applier.lastReloadApplied, isTrue);
      });
    });

    test('重载一定是停下再启动的平台：状态一直没动，到时限算没有生效，提示留着', () {
      fakeAsync((async) {
        final applier = pendingApplier(async, restarts: true);
        applier.reconnect();
        async.elapse(RuleApplier.defaultRestartTimeout + const Duration(seconds: 1));
        expect(applier.lastReloadApplied, isFalse);
        expect(applier.pending.value, isTrue);
      });
    });

    test('停下以后没有再启动起来：不说已生效；已经断开，提示不留（下次连接用的就是新配置）', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        var done = false;
        applier.reconnect().then((_) => done = true);
        async.flushMicrotasks();
        vpn.push(const ProxyStopping());
        async.flushMicrotasks();
        vpn.push(const ProxyStopped());
        async.flushMicrotasks();
        async.elapse(RuleApplier.defaultRestartTimeout - const Duration(seconds: 1));
        expect(done, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(done, isTrue);
        expect(applier.pending.value, isFalse);
        expect(applier.lastReloadApplied, isFalse);
      });
    });

    test('内核报重载失败：提示留着（规则没有生效），可以再点', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        applier.reconnect();
        async.flushMicrotasks();
        vpn.pushError(StateError('reload failed'));
        async.elapse(const Duration(seconds: 5));
        expect(applier.pending.value, isTrue);
        // 再点一次：再发一次重载
        applier.reconnect();
        async.flushMicrotasks();
        expect(vpn.reloads, 2);
      });
    });

    test('确认期间又点了一次：不发第二次重载', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        applier.reconnect();
        async.flushMicrotasks();
        applier.reconnect();
        applier.reconnect();
        async.elapse(settle + const Duration(seconds: 1));
        expect(vpn.reloads, 1);
        expect(applier.pending.value, isFalse);
      });
    });

    test('内核正在启动：不发重载（没有东西可重载），提示留着，等连上以后再点', () {
      fakeAsync((async) {
        final applier = make();
        vpn.push(const ProxyStarting());
        async.flushMicrotasks();
        applier.reconnect();
        async.elapse(settle + const Duration(seconds: 1));
        expect(merged, 1);
        expect(vpn.reloads, 0);
        expect(applier.pending.value, isTrue);
      });
    });

    test('合并期间连接断了：不发重载，也不说已生效；提示消失（下次连接用的就是新配置）', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        gate = Completer<void>();
        applier.reconnect();
        async.flushMicrotasks();
        vpn.push(const ProxyStopped());
        async.flushMicrotasks();
        release();
        async.elapse(settle + const Duration(seconds: 1));
        expect(vpn.reloads, 0);
        expect(applier.pending.value, isFalse);
      });
    });

    test('等内核确认的时候又改了一条规则：这一条不能丢，确认结束后再合并一次并标记「待生效」', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        applier.reconnect();
        async.flushMicrotasks();
        expect(merged, 2);
        applier.request();
        async.elapse(settle + const Duration(seconds: 1));
        expect(merged, 3);
        expect(vpn.reloads, 1, reason: '后来这一条没有点「重新连接」，不重载');
        expect(applier.pending.value, isTrue);
      });
    });

    test('确认结束以后不再盯着内核的报错：之后别的命令出错，不把提示弄回来', () {
      fakeAsync((async) {
        final applier = pendingApplier(async);
        applier.reconnect();
        async.elapse(settle + const Duration(seconds: 1));
        expect(applier.pending.value, isFalse);
        vpn.pushError(StateError('later, unrelated'));
        async.elapse(const Duration(seconds: 5));
        expect(applier.pending.value, isFalse);
      });
    });
  });

  test('内核已经由别处重载过（换订阅、订阅更新、改设置都会合并并重载）：「待生效」撤掉，不再让人多断一次', () {
    fakeAsync((async) {
      final applier = make();
      connect(async);
      applier.request();
      async.flushMicrotasks();
      expect(applier.pending.value, isTrue);
      applier.reloadedElsewhere();
      expect(applier.pending.value, isFalse);
    });
  });

  group('合并失败', () {
    test('不留下「要重载」的标志：下一次普通改动只合并，不会擅自重载内核', () {
      fakeAsync((async) {
        final applier = make();
        connect(async);
        gate = Completer<void>();
        failNext = true;
        applier.reconnect();
        async.flushMicrotasks();
        release();
        async.elapse(settle + const Duration(seconds: 1));
        expect(vpn.reloads, 0, reason: '合并没成功，不重载');

        applier.request();
        async.elapse(settle + const Duration(seconds: 1));
        expect(vpn.reloads, 0, reason: '没点「重新连接」不该重载内核');
        expect(applier.pending.value, isTrue);
      });
    });
  });
}

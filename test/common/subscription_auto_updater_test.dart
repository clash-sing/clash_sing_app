import 'dart:async';

import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_test/flutter_test.dart';

ProfileEntry _entry({
  int id = 1,
  String url = 'https://example.com/sub',
  int? interval,
  DateTime? lastUpdated,
}) =>
    ProfileEntry(
      id: id,
      userOrder: id,
      name: 'p$id',
      url: url,
      lastUpdated: lastUpdated,
      autoUpdateInterval: interval,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime(2026, 11, 11, 12, 0, 0);

  group('isProfileDue', () {
    test('周期为空不更新', () {
      expect(isProfileDue(_entry(), now), isFalse);
    });

    test('file URI 与 Windows 盘符路径均视为本地文件不更新', () {
      expect(
        isProfileDue(
          _entry(url: 'file:///tmp/a.json', interval: 15, lastUpdated: null),
          now,
        ),
        isFalse,
      );
      expect(
        isProfileDue(
          _entry(url: r'C:\Users\a\sub.json', interval: 15, lastUpdated: null),
          now,
        ),
        isFalse,
      );
    });

    test('从未更新过视为到期', () {
      expect(isProfileDue(_entry(interval: 1440), now), isTrue);
    });

    test('到达周期边界（等号）视为到期', () {
      expect(
        isProfileDue(
          _entry(interval: 15, lastUpdated: now.subtract(const Duration(minutes: 15))),
          now,
        ),
        isTrue,
      );
      expect(
        isProfileDue(
          _entry(
            interval: 15,
            lastUpdated: now.subtract(const Duration(minutes: 14, seconds: 59)),
          ),
          now,
        ),
        isFalse,
      );
    });

    test('周期小于 15 按 15 分钟兜底', () {
      expect(
        isProfileDue(
          _entry(interval: 1, lastUpdated: now.subtract(const Duration(minutes: 10))),
          now,
        ),
        isFalse,
      );
      expect(
        isProfileDue(
          _entry(interval: 1, lastUpdated: now.subtract(const Duration(minutes: 15))),
          now,
        ),
        isTrue,
      );
    });

    test('URL 无法解析时不抛异常，按周期判定', () {
      expect(
        isProfileDue(
          _entry(url: 'http://[::1', interval: 15, lastUpdated: null),
          now,
        ),
        isTrue,
      );
    });
  });

  group('checkDue / updateNow', () {
    late List<int> calls;
    late Set<int> failed;
    late Completer<bool>? gate;
    late List<ProfileEntry> profiles;
    int? last;

    SubscriptionAutoUpdater build() => SubscriptionAutoUpdater(
          now: () => now,
          profiles: () => profiles,
          last: () => last,
          syncProfile: (id, {silent = true}) async {
            calls.add(id);
            if (gate != null) return gate!.future;
            return !failed.contains(id);
          },
          failureBackoff: const Duration(minutes: 5),
        );

    setUp(() {
      calls = [];
      failed = {};
      gate = null;
      profiles = [];
      last = null;
    });

    test('仅更新到期项并按 lastUpdated 最旧优先（null 最前）', () async {
      profiles = [
        _entry(id: 1), // 周期空
        _entry(id: 2, interval: 60, lastUpdated: now.subtract(const Duration(hours: 2))),
        _entry(id: 3, interval: 60, lastUpdated: now.subtract(const Duration(minutes: 30))),
        _entry(id: 4, interval: 60), // 从未更新
      ];
      await build().checkDue();
      expect(calls, [4, 2]);
    });

    test('指定的那一个最后更新，其余仍是最旧的先', () async {
      last = 4;
      profiles = [
        _entry(id: 2, interval: 60, lastUpdated: now.subtract(const Duration(hours: 2))),
        _entry(id: 3, interval: 60, lastUpdated: now.subtract(const Duration(hours: 3))),
        _entry(id: 4, interval: 60), // 从未更新
      ];
      await build().checkDue();
      expect(calls, [3, 2, 4]);
    });

    test('这一轮轮到它以前，连接前已经更新过：不再更新一次', () async {
      ProfileEntry due(int id, int hours) =>
          _entry(id: id, interval: 60, lastUpdated: now.subtract(Duration(hours: hours)));
      last = 1;
      profiles = [due(1, 5), due(2, 4), due(3, 3)];
      final gates = {1: Completer<void>(), 2: Completer<void>(), 3: Completer<void>()};
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => profiles,
        last: () => last,
        syncProfile: (id, {silent = true}) async {
          calls.add(id);
          await gates[id]!.future;
          profiles = [for (final p in profiles) p.id == id ? _entry(id: id, interval: 60, lastUpdated: now) : p];
          return true;
        },
      );
      final round = updater.checkDue();
      await Future<void>.delayed(Duration.zero);
      final beforeConnect = updater.updateNow(1);
      gates[2]!.complete();
      gates[1]!.complete();
      expect(await beforeConnect, isTrue);
      gates[3]!.complete();
      await round;
      expect(calls.where((id) => id == 1), hasLength(1));
    });

    test('失败后退避期内不重试', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
      ];
      failed = {1};
      final updater = build();
      await updater.checkDue();
      expect(calls, [1]);

      await updater.checkDue(); // 同一时刻
      expect(calls, [1]);
    });

    test('退避期过后重新尝试', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
      ];
      failed = {1};
      var current = now;
      final updater = SubscriptionAutoUpdater(
        now: () => current,
        profiles: () => profiles,
        syncProfile: (id, {silent = true}) async {
          calls.add(id);
          return !failed.contains(id);
        },
        failureBackoff: const Duration(minutes: 5),
      );
      await updater.checkDue();
      current = now.add(const Duration(minutes: 6));
      await updater.checkDue();
      expect(calls, [1, 1]);
    });

    test('成功后清除退避，下一次到期立即更新', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
      ];
      failed = {1};
      var current = now;
      final updater = SubscriptionAutoUpdater(
        now: () => current,
        profiles: () => profiles,
        syncProfile: (id, {silent = true}) async {
          calls.add(id);
          return !failed.contains(id);
        },
        failureBackoff: const Duration(minutes: 5),
      );
      await updater.checkDue(); // 失败，进入退避（至 now+5m）
      expect(calls, [1]);

      // 退避窗口内用 updateNow 强制成功 → 清除退避
      current = now.add(const Duration(minutes: 1));
      failed = {};
      expect(await updater.updateNow(1), isTrue);
      expect(calls, [1, 1]);

      // 仍在原退避窗口内（now+2m）、且订阅仍到期：自动检查应再次尝试
      current = now.add(const Duration(minutes: 2));
      failed = {1};
      await updater.checkDue();
      expect(calls, [1, 1, 1]);
    });

    test('updateNow 忽略退避并立即更新', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
      ];
      failed = {1};
      final updater = build();
      await updater.checkDue();
      expect(calls, [1]);

      expect(await updater.updateNow(1), isFalse);
      expect(calls, [1, 1]);
    });

    test('同一订阅在途时 updateNow 返回同一 future，底层只调用一次', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
      ];
      gate = Completer<bool>();
      final updater = build();

      final first = updater.updateNow(1);
      final second = updater.updateNow(1);
      expect(identical(first, second), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [1]);

      gate!.complete(true);
      expect(await first, isTrue);
    });

    test('单个订阅抛异常不中断本轮，也不向调用方抛出', () async {
      profiles = [
        _entry(id: 1, interval: 15, lastUpdated: now.subtract(const Duration(hours: 1))),
        _entry(id: 2, interval: 15, lastUpdated: now.subtract(const Duration(hours: 2))),
      ];
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => profiles,
        last: () => null,
        syncProfile: (id, {silent = true}) async {
          calls.add(id);
          if (id == 2) throw StateError('boom');
          return true;
        },
      );

      await expectLater(updater.checkDue(), completes);
      expect(calls, [2, 1]);
    });

    test('读取订阅列表抛异常时 checkDue 不抛出', () async {
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => throw StateError('db down'),
        syncProfile: (id, {silent = true}) async => true,
      );
      await expectLater(updater.checkDue(), completes);
    });
  });

  group('nextUpdateAt：界面不在时，系统任务按它排时间', () {
    SubscriptionAutoUpdater build(List<ProfileEntry> profiles, {ProfileSync? sync}) => SubscriptionAutoUpdater(
          now: () => now,
          profiles: () => profiles,
          syncProfile: sync ?? (id, {silent = true}) async => true,
          failureBackoff: const Duration(minutes: 5),
        );

    test('没有开自动更新的订阅时为空', () {
      expect(build([_entry(), _entry(id: 2, url: 'file:///tmp/a.json', interval: 15)]).nextUpdateAt(), isNull);
    });

    test('取最早到期的那一个', () {
      final updater = build([
        _entry(id: 1, interval: 60, lastUpdated: now.subtract(const Duration(minutes: 10))),
        _entry(id: 2, interval: 60, lastUpdated: now.subtract(const Duration(minutes: 40))),
      ]);
      expect(updater.nextUpdateAt(), now.add(const Duration(minutes: 20)));
    });

    test('已经过期或从未更新的是现在，不是过去的时刻', () {
      expect(build([_entry(interval: 60, lastUpdated: DateTime(2020))]).nextUpdateAt(), now);
      expect(build([_entry(interval: 60)]).nextUpdateAt(), now);
    });

    test('周期小于 15 分钟按 15 分钟算，和到期判定一致', () {
      expect(build([_entry(interval: 1, lastUpdated: now)]).nextUpdateAt(), now.add(const Duration(minutes: 15)));
    });

    test('刚失败过的等退避期过后', () async {
      final updater = build(
        [_entry(interval: 15, lastUpdated: now.subtract(const Duration(hours: 1)))],
        sync: (id, {silent = true}) async => false,
      );
      await updater.checkDue();
      expect(updater.nextUpdateAt(), now.add(const Duration(minutes: 5)));
    });
  });

  group('把下一次更新的时间交给系统任务', () {
    test('离开前台时交一次；没有订阅要更新时交空值', () {
      final scheduled = <DateTime?>[];
      var profiles = [_entry(interval: 60, lastUpdated: now)];
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => profiles,
        syncProfile: (id, {silent = true}) async => true,
        scheduleNext: scheduled.add,
      );

      updater.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(scheduled, [now.add(const Duration(hours: 1))]);

      profiles = [_entry()];
      updater.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(scheduled, [now.add(const Duration(hours: 1)), null]);
    });

    test('在后台更新过以后重新交一次，没有东西到期时不交；在前台时都不交，由界面更新', () async {
      final scheduled = <DateTime?>[];
      var profiles = [_entry(interval: 60, lastUpdated: now)];
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => profiles,
        syncProfile: (id, {silent = true}) async {
          profiles = [_entry(interval: 60, lastUpdated: now)];
          return true;
        },
        scheduleNext: scheduled.add,
      );
      final due = [_entry(interval: 60, lastUpdated: now.subtract(const Duration(hours: 2)))];
      profiles = due;
      await updater.checkDue();
      expect(scheduled, isEmpty, reason: '在前台');

      updater.didChangeAppLifecycleState(AppLifecycleState.paused);
      scheduled.clear();
      await updater.checkDue();
      expect(scheduled, isEmpty, reason: '没有东西到期');

      profiles = due;
      await updater.checkDue();
      expect(scheduled, [now.add(const Duration(hours: 1))]);

      updater.didChangeAppLifecycleState(AppLifecycleState.resumed);
      addTearDown(updater.stop);
      profiles = due;
      await updater.checkDue();
      expect(scheduled, hasLength(1), reason: '回到前台');
    });
  });

  test('回到前台：先读后台更新的结果，读完才检查到期，不把后台刚更新过的再下载一次', () async {
    var profiles = [_entry(interval: 60, lastUpdated: now.subtract(const Duration(hours: 2)))];
    final read = Completer<void>();
    var reading = 0;
    var synced = 0;
    final updater = SubscriptionAutoUpdater(
      now: () => now,
      profiles: () => profiles,
      syncProfile: (id, {silent = true}) async {
        synced++;
        return true;
      },
      catchUp: () {
        reading++;
        return read.future;
      },
    );
    addTearDown(updater.stop);

    updater.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(reading, 1, reason: '马上读，不等 2 秒防抖');
    final check = updater.checkDue();
    await pumpEventQueue();
    expect(synced, 0, reason: '还没读完');

    profiles = [_entry(interval: 60, lastUpdated: now)];
    read.complete();
    await check;
    expect(synced, 0, reason: '后台刚更新过');
  });

  group('在后台检查到期（界面进程解冻后，周期检查可能先于「回到前台」的通知）', () {
    final due = _entry(interval: 60, lastUpdated: now.subtract(const Duration(hours: 2)));
    final fresh = _entry(interval: 60, lastUpdated: now);
    late List<ProfileEntry> profiles;
    late int reading;
    late int synced;
    late List<DateTime?> scheduled;

    setUp(() {
      profiles = [due];
      reading = 0;
      synced = 0;
      scheduled = [];
    });

    SubscriptionAutoUpdater paused({Future<void> Function()? catchUp}) => SubscriptionAutoUpdater(
          now: () => now,
          profiles: () => profiles,
          syncProfile: (id, {silent = true}) async {
            synced++;
            profiles = [fresh];
            return true;
          },
          scheduleNext: scheduled.add,
          catchUp: catchUp,
        )
          ..didChangeAppLifecycleState(AppLifecycleState.paused)
          ..stop();

    test('有到期的：先读后台更新的结果，后台刚更新过的不再下载一次', () async {
      await paused(catchUp: () async {
        reading++;
        profiles = [fresh];
      }).checkDue();
      expect(synced, 0, reason: '后台刚更新过，不应该再下载');
      expect(reading, 1);
    });

    test('后台没有更新过：照常下载一次，再把下一次的时间交给系统任务', () async {
      final updater = paused(catchUp: () async => reading++);
      scheduled.clear();
      await updater.checkDue();
      expect(reading, 1);
      expect(synced, 1);
      expect(scheduled, [now.add(const Duration(hours: 1))]);
    });

    test('没有到期的：不读', () async {
      profiles = [fresh];
      await paused(catchUp: () async => reading++).checkDue();
      expect(reading, 0);
      expect(synced, 0);
    });

    test('读的时候出错：照常下载', () async {
      await paused(catchUp: () async => throw StateError('读不了')).checkDue();
      expect(synced, 1);
    });

    test('没有传 catchUp（桌面、后台任务自己的调度器）：照常下载', () async {
      await paused().checkDue();
      expect(synced, 1);
    });

    test('在前台：检查时不另外读', () async {
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => profiles,
        syncProfile: (id, {silent = true}) async {
          synced++;
          return true;
        },
        catchUp: () async => reading++,
      );
      await updater.checkDue();
      expect(reading, 0);
      expect(synced, 1);
    });
  });

  test('读后台更新的结果时出错：照常检查到期', () async {
    var synced = 0;
    final updater = SubscriptionAutoUpdater(
      now: () => now,
      profiles: () => [_entry(interval: 60, lastUpdated: now.subtract(const Duration(hours: 2)))],
      syncProfile: (id, {silent = true}) async {
        synced++;
        return true;
      },
      catchUp: () async => throw StateError('读不了'),
    );
    addTearDown(updater.stop);
    updater.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await updater.checkDue();
    expect(synced, 1);
  });

  group('启动调度时', () {
    // 生命周期状态是整个测试绑定共用的
    setUp(WidgetsBinding.instance.resetInternalState);
    tearDown(WidgetsBinding.instance.resetInternalState);

    List<DateTime?> startWhile(AppLifecycleState state) {
      final scheduled = <DateTime?>[];
      WidgetsBinding.instance.handleAppLifecycleStateChanged(state);
      final updater = SubscriptionAutoUpdater(
        now: () => now,
        profiles: () => [_entry(interval: 60, lastUpdated: now)],
        syncProfile: (id, {silent = true}) async => true,
        scheduleNext: scheduled.add,
      )..start();
      addTearDown(updater.stop);
      return scheduled;
    }

    test('App 已经在后台（冷启动后马上回到主屏幕）：把下一次更新的时间交给系统任务', () {
      expect(startWhile(AppLifecycleState.paused), [now.add(const Duration(hours: 1))]);
    });

    test('App 在前台：不交', () {
      expect(startWhile(AppLifecycleState.resumed), isEmpty);
    });
  });
}

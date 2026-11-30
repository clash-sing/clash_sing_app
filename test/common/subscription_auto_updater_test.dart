import 'dart:async';

import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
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

    SubscriptionAutoUpdater build() => SubscriptionAutoUpdater(
          now: () => now,
          profiles: () => profiles,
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
}

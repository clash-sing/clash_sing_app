import 'dart:async';

import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeUpdater extends SubscriptionAutoUpdater {
  FakeUpdater({this.due = true, this.result = true, this.gate, this.throwing = false})
      : super(
          profiles: () => const [],
          syncProfile: (id, {silent = true}) async => true,
        );

  bool due;
  bool result;
  bool throwing;
  Completer<bool>? gate;
  int updateCalls = 0;
  final List<int> updatedIds = [];

  @override
  bool isDue(ProfileEntry p) => due;

  @override
  Future<bool> updateNow(int profileId) {
    updateCalls++;
    updatedIds.add(profileId);
    if (throwing) throw StateError('boom');
    if (gate != null) return gate!.future;
    return Future.value(result);
  }
}

ProfileEntry _selected() => ProfileEntry(
      id: 7,
      userOrder: 0,
      name: 'A',
      url: 'https://example.com/sub',
    );

void main() {
  // 初始化测试绑定：SnackBarUtil 的全局 key 访问依赖 WidgetsBinding，
  // 未初始化时会在到期路径抛出 "Binding has not yet been initialized"
  TestWidgetsFlutterBinding.ensureInitialized();

  test('未到期不调用更新', () async {
    final fake = FakeUpdater(due: false);
    await ensureSubscriptionFresh(updater: fake, selectedProfile: _selected);
    expect(fake.updateCalls, 0);
  });

  test('无选中订阅直接返回', () async {
    final fake = FakeUpdater();
    await ensureSubscriptionFresh(updater: fake, selectedProfile: () => null);
    expect(fake.updateCalls, 0);
  });

  test('到期时等待更新完成后返回', () async {
    final fake = FakeUpdater(gate: Completer<bool>());
    final future = ensureSubscriptionFresh(updater: fake, selectedProfile: _selected);
    await Future<void>.delayed(Duration.zero);
    expect(fake.updateCalls, 1);
    expect(fake.updatedIds, [7]);

    fake.gate!.complete(true);
    await expectLater(future, completes);
  });

  test('更新失败放行，不抛异常', () async {
    final fake = FakeUpdater(result: false);
    await expectLater(
      ensureSubscriptionFresh(updater: fake, selectedProfile: _selected),
      completes,
    );
  });

  test('更新挂起时按超时放行', () async {
    final fake = FakeUpdater(gate: Completer<bool>());
    final started = DateTime.now();
    await ensureSubscriptionFresh(
      updater: fake,
      selectedProfile: _selected,
      timeout: const Duration(milliseconds: 20),
    );
    expect(DateTime.now().difference(started), lessThan(const Duration(seconds: 1)));
  });

  test('updateNow 抛异常也放行', () async {
    final fake = FakeUpdater(throwing: true);
    await expectLater(
      ensureSubscriptionFresh(updater: fake, selectedProfile: _selected),
      completes,
    );
  });
}

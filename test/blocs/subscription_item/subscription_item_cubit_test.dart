import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(ProfileStorage.mockInit);

  test('加载不存在的 profile 进入错误态', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);

    await cubit.ensureLoaded(1);

    expect(cubit.state.entryOf(1)?.syncStatus, SyncStatus.error);
    expect(cubit.state.entryOf(1)?.error, contains('不存在'));
  });

  test('已加载的条目不会重复加载', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    final emitted = <SubscriptionItemsState>[];
    final sub = cubit.stream.listen(emitted.add);
    addTearDown(sub.cancel);

    await cubit.ensureLoaded(1);
    await pumpEventQueue(); // stream 事件异步投递，等两次 emit 落定
    final countAfterFirst = emitted.length;
    await cubit.ensureLoaded(1);
    await pumpEventQueue();

    expect(countAfterFirst, greaterThan(0));
    expect(emitted.length, countAfterFirst);
  });

  test('invalidate 清理已删除订阅的缓存', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    await cubit.ensureLoaded(1);
    expect(cubit.state.entryOf(1), isNotNull);

    cubit.invalidate(1);

    expect(cubit.state.entryOf(1), isNull);
  });
}

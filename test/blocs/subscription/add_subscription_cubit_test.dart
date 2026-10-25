import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('更新表单字段', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit.updateName('订阅A');
    cubit.updateLink('https://example.com/sub');
    cubit.updateInterval(1440);

    expect(cubit.state.name, '订阅A');
    expect(cubit.state.link, 'https://example.com/sub');
    expect(cubit.state.interval, 1440);
  });

  test('validateLink 空值返回空提示', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    expect(cubit.validateLink('', 'empty', 'invalid'), 'empty');
    expect(cubit.validateLink('https://example.com', 'empty', 'invalid'), isNull);
  });

  test('validateInterval 小于 15 返回错误', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    expect(cubit.validateInterval('10', 'invalid'), 'invalid');
    expect(cubit.validateInterval('15', 'invalid'), isNull);
    expect(cubit.validateInterval('', 'invalid'), isNull);
  });
}

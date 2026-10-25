// VpnState 相等性测试：VpnState 依据内核字段做值相等比较；
// error 为一次性展示字段，不参与比较（仅错误变化不应触发 BlocBuilder 重建）。
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('默认构造的两个实例相等', () {
    final a = VpnState();
    final b = VpnState();
    expect(a, equals(b));
    expect(a.hashCode, b.hashCode);
  });

  test('error 不参与相等性比较', () {
    const a = VpnState(error: 'boom');
    const b = VpnState();
    expect(a, equals(b));
  });

  test('copyWith 只改 error 时与原状态相等', () {
    const state = VpnState();
    final next = state.copyWith(error: 'boom');
    expect(next, equals(state));
  });

  test('proxyState 变化后不相等', () {
    const state = VpnState();
    final next = state.copyWith(proxyState: ProxyStarting());
    expect(next, isNot(equals(state)));
  });

  test('error 为一次性字段：其它字段更新即隐式清除', () {
    final errored = VpnState().copyWith(error: '内核启动失败');
    // 内核流推送 proxyState（未带 errMessage）等任意字段更新后，
    // error 应回到 null，VpnErrorListener 的 listenWhen 才能在同一
    // 错误再次发生时重新触发。
    final afterStatePush = errored.copyWith(proxyState: ProxyStarting());
    expect(afterStatePush.error, isNull);
  });
}

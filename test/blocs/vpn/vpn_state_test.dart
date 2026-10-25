// VpnState 相等性测试：所有展示字段（含 error）都参与值相等比较。
// error 必须参与：bloc 会丢弃与当前状态相等的新状态，若 error 不参与，
// 命令失败时「仅 error 变化」的更新会被静默丢弃，监听者收不到提示。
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

  test('error 参与相等性比较', () {
    const a = VpnState(error: 'boom');
    const b = VpnState();
    expect(a, isNot(equals(b)));
  });

  test('copyWith 只改 error 时与原状态不相等', () {
    const state = VpnState();
    final next = state.copyWith(error: 'boom');
    expect(next, isNot(equals(state)));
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

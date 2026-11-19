// VpnState 相等性测试：所有展示字段（含 error）都参与值相等比较。
// error 必须参与：bloc 会丢弃与当前状态相等的新状态，若 error 不参与，
// 命令失败时「仅 error 变化」的更新会被静默丢弃，监听者收不到提示。
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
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

  group('failure：连接失败的原因类别，留到下一次开始连接或连上为止', () {
    test('copyWith 不从 error 推断：只有显式传才记（由 VpnBloc 决定什么算连接失败）', () {
      expect(const VpnState().copyWith(error: 'boom').failure, isNull);
      expect(const VpnState().copyWith(error: 'boom', failure: VpnErrorKind.other).failure, VpnErrorKind.other);
    });

    test('error 清掉以后类别还在（别的字段更新、又一次推送已停止）', () {
      final failed = const VpnState().copyWith(error: 'x', failure: VpnErrorKind.permissionDenied);
      final next = failed.copyWith(clientStatus: null).copyWith(proxyState: const ProxyStopped());
      expect(next.error, isNull);
      expect(next.failure, VpnErrorKind.permissionDenied);
    });

    test('开始连接、连上：清掉，传了也不留', () {
      const failed = VpnState(failure: VpnErrorKind.other);
      expect(failed.copyWith(proxyState: const ProxyStarting()).failure, isNull);
      expect(failed.copyWith(proxyState: const ProxyStarted()).failure, isNull);
      expect(failed.copyWith(proxyState: const ProxyStarted(), failure: VpnErrorKind.other).failure, isNull);
    });

    test('显式传 null：清掉', () {
      expect(const VpnState(failure: VpnErrorKind.other).copyWith(failure: null).failure, isNull);
    });

    test('参与相等性比较', () {
      expect(const VpnState(failure: VpnErrorKind.other), isNot(equals(const VpnState())));
    });
  });
}

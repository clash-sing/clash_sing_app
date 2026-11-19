import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内核状态怎么对应到界面上的五个连接阶段。
void main() {
  test('四个内核状态各对应一个阶段', () {
    expect(connectionPhaseOf(const ProxyStopped(), hasError: false), ConnectionPhase.idle);
    expect(connectionPhaseOf(const ProxyStarting(), hasError: false), ConnectionPhase.connecting);
    expect(connectionPhaseOf(const ProxyStarted(), hasError: false), ConnectionPhase.connected);
    expect(connectionPhaseOf(const ProxyStopping(), hasError: false), ConnectionPhase.disconnecting);
  });

  test('已停止并且带着报错：连接失败', () {
    expect(connectionPhaseOf(const ProxyStopped(), hasError: true), ConnectionPhase.failed);
  });

  test('报错只在已停止时才算失败；连着的时候命令报错不改变阶段', () {
    expect(connectionPhaseOf(const ProxyStarted(), hasError: true), ConnectionPhase.connected);
    expect(connectionPhaseOf(const ProxyStarting(), hasError: true), ConnectionPhase.connecting);
  });

  test('电源键能不能当开关用：有订阅，或者内核没停（连着的时候订阅没了，还得能断开）', () {
    expect(powerOperable(profileId: 1, state: const ProxyStopped()), isTrue);
    expect(powerOperable(profileId: 0, state: const ProxyStopped()), isFalse);
    expect(powerOperable(profileId: 0, state: const ProxyStarted()), isTrue);
    expect(powerOperable(profileId: 0, state: const ProxyStopping()), isTrue);
    expect(powerOperable(profileId: 0, state: const ProxyStarting()), isTrue);
  });
}

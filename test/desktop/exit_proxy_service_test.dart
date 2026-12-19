import 'package:clash_sing_app/src/desktop/exit_proxy_service.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记录调用、可注入异常的假 applier（stateError/stopError 分别注入）。
class _FakeApplier implements ExitProxyApplier {
  _FakeApplier(this.state, {this.stateError, this.stopError});
  ProxyState state;
  Object? stateError;
  Object? stopError;
  int stateCalls = 0;
  int stopCalls = 0;

  @override
  Future<ProxyState> currentState() async {
    stateCalls++;
    if (stateError != null) throw stateError!;
    return state;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    if (stopError != null) throw stopError!;
  }
}

ExitProxyService _svc({
  required bool isWindows,
  bool isMacOS = false,
  required bool keepProxyOnExit,
  required _FakeApplier applier,
}) {
  return ExitProxyService(
    isWindows: () => isWindows,
    isMacOS: () => isMacOS,
    keepProxyOnExit: () => keepProxyOnExit,
    applier: applier,
  );
}

void main() {
  group('ExitProxyService 非 Windows/macOS', () {
    test('无论设置与状态如何均不停止，也不查状态', () async {
      final fake = _FakeApplier(const ProxyStarted());
      await _svc(isWindows: false, keepProxyOnExit: false, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 0);
      expect(fake.stateCalls, 0);
    });
  });

  group('ExitProxyService Windows + 「保持代理开启」开启', () {
    test('代理运行中也不停止', () async {
      final fake = _FakeApplier(const ProxyStarted());
      await _svc(isWindows: true, keepProxyOnExit: true, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 0);
      expect(fake.stateCalls, 0);
    });
  });

  group('ExitProxyService Windows + 「保持代理开启」关闭(默认)', () {
    test('代理已启动时停止', () async {
      final fake = _FakeApplier(const ProxyStarted());
      await _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 1);
    });

    test('代理启动中时也停止', () async {
      final fake = _FakeApplier(const ProxyStarting());
      await _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 1);
    });

    test('代理已停止时不重复停止', () async {
      final fake = _FakeApplier(const ProxyStopped());
      await _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 0);
    });

    test('代理停止中时不重复停止', () async {
      final fake = _FakeApplier(const ProxyStopping());
      await _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
          .stopIfConfigured();
      expect(fake.stopCalls, 0);
    });
  });

  group('ExitProxyService macOS', () {
    test('保持代理开启关闭时停止运行中的代理', () async {
      final fake = _FakeApplier(const ProxyStarted());
      await _svc(
        isWindows: false,
        isMacOS: true,
        keepProxyOnExit: false,
        applier: fake,
      ).stopIfConfigured();
      expect(fake.stopCalls, 1);
    });

    test('保持代理开启开启时不停止运行中的代理', () async {
      final fake = _FakeApplier(const ProxyStarted());
      await _svc(
        isWindows: false,
        isMacOS: true,
        keepProxyOnExit: true,
        applier: fake,
      ).stopIfConfigured();
      expect(fake.stopCalls, 0);
      expect(fake.stateCalls, 0);
    });
  });

  group('ExitProxyService best-effort', () {
    test('查状态抛异常时不抛、不停止', () async {
      final fake =
          _FakeApplier(const ProxyStarted(), stateError: StateError('boom'));
      await expectLater(
        _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
            .stopIfConfigured(),
        completes,
      );
      expect(fake.stopCalls, 0);
    });

    test('停止抛异常时不抛', () async {
      final fake =
          _FakeApplier(const ProxyStarted(), stopError: StateError('boom'));
      await expectLater(
        _svc(isWindows: true, keepProxyOnExit: false, applier: fake)
            .stopIfConfigured(),
        completes,
      );
      expect(fake.stopCalls, 1);
    });
  });
}

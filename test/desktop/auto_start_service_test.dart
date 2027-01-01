import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记录调用、可注入异常的假 applier。
class _FakeApplier implements AutoStartApplier {
  _FakeApplier({this.exists = false, this.error});
  bool exists;
  Object? error;
  String? writtenPath;
  int removeCalls = 0;

  void _maybeThrow() {
    if (error != null) throw error!;
  }

  @override
  bool valueExists() {
    _maybeThrow();
    return exists;
  }

  @override
  Future<void> write(String exePath) async {
    _maybeThrow();
    writtenPath = exePath;
  }

  @override
  Future<void> remove() async {
    _maybeThrow();
    removeCalls++;
  }
}

void main() {
  group('AutoStartService 非 Windows/macOS', () {
    test('isEnabled 恒为 false 且不触碰 applier', () {
      final fake = _FakeApplier(exists: true);
      final svc = AutoStartService(
        isWindows: () => false,
        isMacOS: () => false,
        applier: fake,
      );
      expect(svc.isEnabled, isFalse);
      expect(svc.launchedAtLogin, isFalse);
    });

    test('enable/disable 均为空操作，不写不删', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(
        isWindows: () => false,
        isMacOS: () => false,
        applier: fake,
      );
      await svc.enable();
      await svc.disable();
      expect(fake.writtenPath, isNull);
      expect(fake.removeCalls, 0);
    });
  });

  group('AutoStartService macOS', () {
    test('init 同步系统开关状态与登录项启动标记', () async {
      final svc = AutoStartService(
        isWindows: () => false,
        isMacOS: () => true,
        macStartupLoader: () async => (
          autoStartEnabled: true,
          launchedAsLoginItem: true,
        ),
      );
      expect(svc.isEnabled, isFalse);
      await svc.init();
      expect(svc.isEnabled, isTrue);
      expect(svc.launchedAtLogin, isTrue);
    });

    test('enable / disable / refresh 与系统返回值同步', () async {
      var systemState = false;
      final svc = AutoStartService(
        isWindows: () => false,
        isMacOS: () => true,
        macStatusLoader: () async => systemState,
        macStatusSetter: (enabled) async {
          systemState = enabled;
          return systemState;
        },
      );
      await svc.enable();
      expect(svc.isEnabled, isTrue);
      await svc.disable();
      expect(svc.isEnabled, isFalse);

      // 模拟用户在 macOS 系统设置里外部开启登录项
      systemState = true;
      await svc.refresh();
      expect(svc.isEnabled, isTrue);
    });

    test('macOS 原生桥接抛异常时 best-effort 不抛', () async {
      final svc = AutoStartService(
        isWindows: () => false,
        isMacOS: () => true,
        macStartupLoader: () async => throw StateError('boom'),
        macStatusLoader: () async => throw StateError('boom'),
        macStatusSetter: (_) async => throw StateError('boom'),
      );
      await expectLater(svc.init(), completes);
      await expectLater(svc.enable(), completes);
      await expectLater(svc.disable(), completes);
      await expectLater(svc.refresh(), completes);
      expect(svc.isEnabled, isFalse);
    });
  });

  group('AutoStartService Windows', () {
    test('isEnabled 反映 applier.valueExists', () {
      final on = AutoStartService(
          isWindows: () => true, applier: _FakeApplier(exists: true));
      final off = AutoStartService(
          isWindows: () => true, applier: _FakeApplier(exists: false));
      expect(on.isEnabled, isTrue);
      expect(off.isEnabled, isFalse);
    });

    test('enable 写入用双引号包裹的 exe 路径，后面带 --autostart（开机时不弹出窗口）', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(isWindows: () => true, applier: fake);
      await svc.enable();
      // 防止路径含空格被 Run 键错误解析：路径外面必须有双引号。
      expect(fake.writtenPath, isNotNull);
      expect(fake.writtenPath!.startsWith('"'), isTrue);
      expect(fake.writtenPath!.endsWith('" $autoStartArg'), isTrue);
    });

    test('disable 调用 applier.remove', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(isWindows: () => true, applier: fake);
      await svc.disable();
      expect(fake.removeCalls, 1);
    });
  });

  group('AutoStartService best-effort', () {
    test('applier 抛异常时 enable 不抛', () async {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      await expectLater(svc.enable(), completes);
    });

    test('applier 抛异常时 disable 不抛', () async {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      await expectLater(svc.disable(), completes);
    });

    test('applier 抛异常时 isEnabled 返回 false 且不抛', () {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      expect(svc.isEnabled, isFalse);
    });
  });
}

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:clash_sing_app/src/desktop/windows_installer.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';

/// App 内更新的最后一步：启动安装程序，管理员确认通过后 App 正常退出。
void main() {
  late List<(String, List<String>)> started;
  late Completer<int> exited;
  late bool ready;
  late int quits;

  setUp(() {
    started = [];
    exited = Completer<int>();
    ready = false;
    quits = 0;
  });

  WindowsInstaller installer() => WindowsInstaller(
    start: (path, args) async {
      started.add((path, args));
      return (exitCode: exited.future);
    },
    isReady: () => ready,
    quit: () async => quits++,
    poll: const Duration(milliseconds: 5),
  );

  test('静默安装，进度窗口上没有「取消」，不自动重启电脑，并告诉安装程序是哪个进程在更新', () async {
    exited.complete(1);
    await installer().run(File(r'C:\cache\new.exe'));
    expect(started, hasLength(1));
    expect(started.single.$1, r'C:\cache\new.exe');
    expect(started.single.$2, ['/SILENT', '/NOCANCEL', '/NORESTART', '/INAPPUPDATE=$pid']);
  });

  test('等管理员确认时 App 不退出，连接不断；确认通过后才退出', () async {
    final done = installer().run(File('new.exe'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(quits, 0);
    var returned = false;
    unawaited(done.whenComplete(() => returned = true));
    ready = true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(quits, 1);
    // App 正在关闭：不返回，对话框不会闪回「安装」
    expect(returned, isFalse);
  });

  test('管理员确认点了「否」：安装程序自己退出，App 留着', () async {
    final done = installer().run(File('new.exe'));
    exited.complete(1);
    await done;
    expect(quits, 0);
  });

  test('等确认时又点了一次「安装」：不启动第二个安装程序；点「否」以后能再来一次', () async {
    final it = installer();
    final first = it.run(File('new.exe'));
    final second = it.run(File('new.exe'));
    exited.complete(1);
    await Future.wait([first, second]);
    expect(started, hasLength(1));
    await it.run(File('new.exe'));
    expect(started, hasLength(2));
  });

  test('安装程序启动不了：抛出异常，App 留着', () async {
    final broken = WindowsInstaller(
      start: (_, _) async => throw const ProcessException('new.exe', []),
      isReady: () => false,
      quit: () async => quits++,
      poll: const Duration(milliseconds: 5),
    );
    await expectLater(broken.run(File('new.exe')), throwsA(isA<ProcessException>()));
    expect(quits, 0);
  });

  group('安装程序的互斥量', () {
    test('没有时不算确认通过', () => expect(WindowsInstaller.readyMutexExists(), isFalse));

    for (final (name, access) in [('自己能打开', null), ('是别的管理员账号建的，打不开', 'D:')]) {
      test('$name：算确认通过', () {
        final close = _createReadyMutex(access);
        addTearDown(close);
        expect(WindowsInstaller.readyMutexExists(), isTrue);
      });
    }
  }, skip: Platform.isWindows ? false : '要用 Windows 的互斥量');
}

/// 建安装程序的互斥量，返回关掉它的函数。[access] 是它的访问权限（SDDL），「D:」是谁都不许打开。
void Function() _createReadyMutex(String? access) => using((arena) {
  final kernel32 = DynamicLibrary.open('kernel32.dll');
  final attributes = arena<_SecurityAttributes>();
  attributes.ref.length = sizeOf<_SecurityAttributes>();
  if (access != null) {
    final convert = DynamicLibrary.open('advapi32.dll')
        .lookupFunction<
          Int32 Function(Pointer<Utf16>, Uint32, Pointer<Pointer>, Pointer),
          int Function(Pointer<Utf16>, int, Pointer<Pointer>, Pointer)
        >('ConvertStringSecurityDescriptorToSecurityDescriptorW');
    final descriptor = arena<Pointer>();
    expect(convert(access.toNativeUtf16(allocator: arena), 1, descriptor, nullptr), isNot(0));
    attributes.ref.descriptor = descriptor.value;
  }
  final create = kernel32
      .lookupFunction<
        Pointer Function(Pointer<_SecurityAttributes>, Int32, Pointer<Utf16>),
        Pointer Function(Pointer<_SecurityAttributes>, int, Pointer<Utf16>)
      >('CreateMutexW');
  final handle = create(attributes, 0, installerReadyMutex.toNativeUtf16(allocator: arena));
  expect(handle, isNot(nullptr));
  final close = kernel32.lookupFunction<Int32 Function(Pointer), int Function(Pointer)>('CloseHandle');
  return () => close(handle);
});

final class _SecurityAttributes extends Struct {
  @Uint32()
  external int length;

  external Pointer descriptor;

  @Int32()
  external int inheritHandle;
}

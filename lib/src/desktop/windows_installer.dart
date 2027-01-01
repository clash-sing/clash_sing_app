import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

/// 安装程序通过管理员确认后建的互斥量，名字和 setup.iss 一致。
const String installerReadyMutex = 'clash_sing_app.installer_ready';

/// 启动了的安装程序。
typedef StartedInstaller = ({Future<int> exitCode});

/// App 内更新的最后一步：启动安装程序，管理员确认通过后 App 正常退出（停内核、写回系统代理）。
/// 安装程序等 App 退出后静默安装，装好再打开 App，见 setup.iss。
///
/// 安装程序以普通权限启动，由它自己请求管理员权限：它靠最初那个普通权限的进程，
/// 才能在装好以后用同一个用户的身份打开 App。
class WindowsInstaller {
  WindowsInstaller({
    Future<StartedInstaller> Function(String path, List<String> args)? start,
    bool Function()? isReady,
    Future<void> Function()? quit,
    this._poll = const Duration(milliseconds: 200),
  }) : _start = start ?? _startProcess,
       _isReady = isReady ?? readyMutexExists,
       _quit = quit ?? TrayService.instance.quit;

  final Future<StartedInstaller> Function(String path, List<String> args) _start;
  final bool Function() _isReady;
  final Future<void> Function() _quit;
  final Duration _poll;

  Future<void>? _running;

  /// 返回表示没有装：安装程序自己退出了（多半是管理员确认点了「否」），App 照常运行。
  /// 确认通过后 App 退出，不返回。
  /// 启动不了时抛出异常。还在等确认时再调一次，不会启动第二个安装程序。
  Future<void> run(File installer) => _running ??= _run(installer).whenComplete(() => _running = null);

  Future<void> _run(File installer) async {
    // 到显示进度时 App 已经关了，这时取消的话 App 不会再打开，所以不给「取消」
    final process = await _start(installer.path, ['/SILENT', '/NOCANCEL', '/NORESTART', '/INAPPUPDATE=$pid']);
    var exited = false;
    process.exitCode.whenComplete(() => exited = true).ignore();
    while (!_isReady()) {
      if (exited) return;
      await Future<void>.delayed(_poll);
    }
    await _quit();
    // 窗口正在关：不返回，返回表示没有装
    await Completer<void>().future;
  }

  static Future<StartedInstaller> _startProcess(String path, List<String> args) async =>
      (exitCode: (await Process.start(path, args)).exitCode);

  @visibleForTesting
  static bool readyMutexExists() => using((arena) {
    const synchronize = 0x00100000;
    const accessDenied = 5;
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    // 两次调用都用 isLeaf，中间不做别的事，免得错误码被别的系统调用改掉
    final openMutex = kernel32
        .lookupFunction<Pointer Function(Uint32, Int32, Pointer<Utf16>), Pointer Function(int, int, Pointer<Utf16>)>(
          'OpenMutexW',
          isLeaf: true,
        );
    final getLastError = kernel32.lookupFunction<Uint32 Function(), int Function()>('GetLastError', isLeaf: true);
    final closeHandle = kernel32.lookupFunction<Int32 Function(Pointer), int Function(Pointer)>('CloseHandle');
    final name = installerReadyMutex.toNativeUtf16(allocator: arena);
    final handle = openMutex(synchronize, 0, name);
    // 标准用户输入别的管理员的密码时，互斥量是那个账号建的，这里打不开，但已经有了
    if (handle == nullptr) return getLastError() == accessDenied;
    closeHandle(handle);
    return true;
  });
}

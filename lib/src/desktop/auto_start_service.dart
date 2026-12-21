import 'dart:ffi';
import 'dart:io' as io;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// 开机自启时的启动参数：带着它启动时窗口不弹出来，只在托盘里（见 main.dart 和
/// windows/runner/flutter_window.cpp）。
const autoStartArg = '--autostart';

/// 注册表读写的抽象接口，便于注入单测（同插件 SystemProxyApplier 思路）。
abstract class AutoStartApplier {
  /// 自启项是否存在于注册表 Run 键。
  bool valueExists();

  /// 写入自启项（exePath 已含必要引号）。
  Future<void> write(String exePath);

  /// 删除自启项（不存在视作成功）。
  Future<void> remove();
}

/// Windows「开机自启」服务：在 `HKCU\…\Run` 读写名为 `ClashSing` 的值。
///
/// - 注册表既是机制也是**权威状态**：[isEnabled] 直接查注册表，不另存 MMKV，
///   保证开关与系统真实状态始终一致（外部用任务管理器/regedit 改动后自动校准）。
/// - 非 Windows：[isEnabled] 恒 `false`，[enable]/[disable] 空操作。
/// - best-effort：FFI 异常仅 `debugPrint`，不抛、不阻断 UI。
///
/// 单例通过 [instance] 访问；测试用构造函数注入 [isWindows] / [applier]。
class AutoStartService {
  AutoStartService({bool Function()? isWindows, AutoStartApplier? applier})
      : _isWindows = isWindows ?? _defaultIsWindows,
        _injectedApplier = applier;

  static bool _defaultIsWindows() => io.Platform.isWindows;

  /// 单例：使用真实平台判定与真实 FFI applier。
  static final AutoStartService instance = AutoStartService();

  final bool Function() _isWindows;
  final AutoStartApplier? _injectedApplier;

  AutoStartApplier get _applier =>
      _injectedApplier ?? _WindowsAutoStartApplier();

  /// 当前是否已注册开机自启：直接查注册表（权威状态）。
  bool get isEnabled {
    if (!_isWindows()) return false;
    try {
      return _applier.valueExists();
    } catch (e) {
      debugPrint('查询开机自启状态失败: $e');
      return false;
    }
  }

  /// 启用开机自启：向 Run 键写入用双引号包裹的 exe 路径。
  Future<void> enable() async {
    if (!_isWindows()) return;
    try {
      // 路径外面加双引号，防止 exe 路径含空格时被 Run 键错误解析。
      // 带上 [autoStartArg]：开机时只在托盘里，不弹出窗口
      await _applier.write('"${io.Platform.resolvedExecutable}" $autoStartArg');
    } catch (e) {
      debugPrint('启用开机自启失败: $e');
    }
  }

  /// 关闭开机自启：删除 Run 键中的值。
  Future<void> disable() async {
    if (!_isWindows()) return;
    try {
      await _applier.remove();
    } catch (e) {
      debugPrint('关闭开机自启失败: $e');
    }
  }
}

/// Windows 注册表实现：操作
/// `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Run` 下的 `ClashSing` 值。
///
/// FFI 写法对照 `flutter_sing_box/lib/src/windows/system_proxy_service.dart`
/// 已验证用法；签名以 `win32` 6.x 为准。
class _WindowsAutoStartApplier implements AutoStartApplier {
  static const _runKey =
      'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run';
  static const _valueName = 'ClashSing';

  @override
  bool valueExists() {
    return using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_QUERY_VALUE, handle) !=
          ERROR_SUCCESS) {
        return false; // Run 键不存在 → 自启项必不存在
      }
      final hKey = HKEY(handle.value);
      try {
        final name = arena.pcwstr(_valueName);
        final typePtr = arena<Uint32>();
        final lenPtr = arena<Uint32>()..value = 0;
        // 先以 lpData=null 询问，返回码判存在性：
        // ERROR_SUCCESS=存在；ERROR_FILE_NOT_FOUND(2) 等其它均视为不存在。
        // 注：win32 包装器内部已固定 lpReserved=nullptr，故公开签名为
        // 5 参（hKey, lpValueName, lpType, lpData, lpcbData）。
        final ret = RegQueryValueEx(hKey, name, typePtr, nullptr, lenPtr);
        return ret == ERROR_SUCCESS;
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  @override
  Future<void> write(String exePath) async {
    using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_SET_VALUE, handle) !=
          ERROR_SUCCESS) {
        return; // 打不开则放弃（best-effort，调用方已 try/catch）
      }
      final hKey = HKEY(handle.value);
      try {
        _setString(hKey, arena.pcwstr(_valueName), exePath, arena);
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  @override
  Future<void> remove() async {
    using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_SET_VALUE, handle) !=
          ERROR_SUCCESS) {
        return;
      }
      final hKey = HKEY(handle.value);
      try {
        RegDeleteValue(hKey, arena.pcwstr(_valueName));
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  /// 写 REG_SZ 字符串值，对照插件 SystemProxyService._setString。
  void _setString(HKEY hKey, PCWSTR name, String value, Arena arena) {
    final valuePtr = arena.pcwstr(value);
    // 含末尾 NUL 的字节数（UTF-16，每 code unit 2 字节）。
    final bytes = (value.length + 1) * sizeOf<Uint16>();
    RegSetValueEx(hKey, name, REG_SZ, valuePtr.cast<Uint8>(), bytes);
  }
}

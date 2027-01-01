import 'dart:ffi';
import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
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

/// 桌面端「开机自启」服务：
/// - Windows：在 `HKCU\…\Run` 读写名为 `ClashSing` 的值（同步查询注册表作为权威状态）；
/// - macOS 13+：经原生桥接读写 `SMAppService.mainApp`（启动时 [init] 预同步系统真实状态，
///   切换开关及窗口重新聚焦时 [refresh] 同步，保证外部在「系统设置 → 登录项」改动后自动校准）；
/// - 其它平台：[isEnabled] 恒 `false`，[enable]/[disable] 空操作；
/// - best-effort：平台异常仅 `debugPrint`，不抛、不阻断 UI。
///
/// 单例通过 [instance] 访问；测试用构造函数注入平台判定与替身实现。
class AutoStartService {
  AutoStartService({
    bool Function()? isWindows,
    bool Function()? isMacOS,
    AutoStartApplier? applier,
    Future<({bool autoStartEnabled, bool launchedAsLoginItem})> Function()? macStartupLoader,
    Future<bool> Function()? macStatusLoader,
    Future<bool> Function(bool enabled)? macStatusSetter,
  }) : _isWindows = isWindows ?? _defaultIsWindows,
       _isMacOS = isMacOS ?? _defaultIsMacOS,
       _injectedApplier = applier,
       _macStartupLoader = macStartupLoader ?? MacDesktopChannel.instance.getStartupInfo,
       _macStatusLoader = macStatusLoader ?? MacDesktopChannel.instance.getAutoStartEnabled,
       _macStatusSetter = macStatusSetter ?? MacDesktopChannel.instance.setAutoStartEnabled;

  static bool _defaultIsWindows() => io.Platform.isWindows;
  static bool _defaultIsMacOS() => io.Platform.isMacOS;

  /// 单例：使用真实平台判定与真实平台实现。
  static final AutoStartService instance = AutoStartService();

  final bool Function() _isWindows;
  final bool Function() _isMacOS;
  final AutoStartApplier? _injectedApplier;
  final Future<({bool autoStartEnabled, bool launchedAsLoginItem})> Function() _macStartupLoader;
  final Future<bool> Function() _macStatusLoader;
  final Future<bool> Function(bool enabled) _macStatusSetter;

  final ValueNotifier<bool> _macEnabled = ValueNotifier(false);
  bool _launchedAtLogin = false;

  AutoStartApplier get _applier =>
      _injectedApplier ?? _WindowsAutoStartApplier();

  /// 本次 macOS 启动是否由系统登录项（`SMAppService` / `--autostart`）拉起。
  bool get launchedAtLogin => _isMacOS() ? _launchedAtLogin : false;

  /// 启动期初始化（仅 macOS 需异步拉取 `SMAppService` 状态与登录项启动标记）。
  Future<void> init() async {
    if (!_isMacOS()) return;
    try {
      final info = await _macStartupLoader();
      _macEnabled.value = info.autoStartEnabled;
      _launchedAtLogin = info.launchedAsLoginItem;
    } catch (e) {
      debugPrint('初始化 macOS 开机自启状态失败: $e');
    }
  }

  /// 从系统重新同步 macOS 开机自启状态（应对用户在系统设置里手动开关登录项）。
  Future<void> refresh() async {
    if (!_isMacOS()) return;
    try {
      _macEnabled.value = await _macStatusLoader();
    } catch (e) {
      debugPrint('刷新 macOS 开机自启状态失败: $e');
    }
  }

  /// [isEnabled] 在 macOS 上变了就通知：系统设置里改了登录项，回到窗口时 [refresh] 才知道。
  Listenable get changes => _macEnabled;

  /// 当前是否已注册开机自启。
  bool get isEnabled {
    if (_isWindows()) {
      try {
        return _applier.valueExists();
      } catch (e) {
        debugPrint('查询开机自启状态失败: $e');
        return false;
      }
    }
    if (_isMacOS()) {
      return _macEnabled.value;
    }
    return false;
  }

  /// 启用开机自启。
  Future<void> enable() async {
    if (_isWindows()) {
      try {
        // 路径外面加双引号，防止 exe 路径含空格时被 Run 键错误解析。
        // 带上 [autoStartArg]：开机时只在托盘里，不弹出窗口
        await _applier.write('"${io.Platform.resolvedExecutable}" $autoStartArg');
      } catch (e) {
        debugPrint('启用开机自启失败: $e');
      }
      return;
    }
    if (_isMacOS()) {
      try {
        _macEnabled.value = await _macStatusSetter(true);
      } catch (e) {
        debugPrint('启用 macOS 开机自启失败: $e');
      }
    }
  }

  /// 关闭开机自启。
  Future<void> disable() async {
    if (_isWindows()) {
      try {
        await _applier.remove();
      } catch (e) {
        debugPrint('关闭开机自启失败: $e');
      }
      return;
    }
    if (_isMacOS()) {
      try {
        _macEnabled.value = await _macStatusSetter(false);
      } catch (e) {
        debugPrint('关闭 macOS 开机自启失败: $e');
      }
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

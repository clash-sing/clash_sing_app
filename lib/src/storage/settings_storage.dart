import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class SettingsStorage {
  SettingsStorage._();
  static final _instance = SettingsStorage._();
  static SettingsStorage get instance => _instance;
  factory SettingsStorage() => _instance;

  /// 仅用于单元测试, 用 [MemoryStorage] 代替默认的 [MmkvStorage]
  static void mockInit() => _storage = MemoryStorage();

  static KeyValueStorage? _storage;
  static KeyValueStorage get storage => _storage ??= MmkvStorage('app-settings');

  ThemeMode get themeMode {
    final String? modeName = storage.getString(_Keys.themeMode);
    return ThemeMode.values.firstWhere(
      (element) => element.name == modeName,
      orElse: () => ThemeMode.system,
    );
  }

  set themeMode(ThemeMode mode) {
    storage.setString(_Keys.themeMode, mode.name);
  }

  Locale? get appLanguage {
    final languageTag = storage.getString(_Keys.appLanguage);
    if (languageTag?.isNotEmpty == true) {
      for (final locale in S.supportedLocales) {
        if (locale.toLanguageTag() == languageTag) {
          return locale;
        }
      }
    }
    return null;
  }

  set appLanguage(Locale? locale) {
    if (locale == null) {
      storage.removeValue(_Keys.appLanguage);
    } else {
      storage.setString(_Keys.appLanguage, locale.toLanguageTag());
    }
  }

  LogLevel? get logLevel {
    final String? level = storage.getString(_Keys.logLevel);
    return LogLevel.fromString(level);
  }

  set logLevel(LogLevel? level) {
    if (level == null) {
      storage.removeValue(_Keys.logLevel);
    } else {
      storage.setString(_Keys.logLevel, level.level);
    }
  }

  String? get userAgent => storage.getString(_Keys.userAgent);
  set userAgent(String? userAgent) {
    if (userAgent == null || userAgent.trim().isEmpty) {
      storage.removeValue(_Keys.userAgent);
    } else {
      storage.setString(_Keys.userAgent, userAgent.trim());
    }
  }

  String? get testUrl => storage.getString(_Keys.testUrl);
  set testUrl(String? testUrl) {
    if (testUrl == null || testUrl.trim().isEmpty) {
      storage.removeValue(_Keys.testUrl);
    } else {
      storage.setString(_Keys.testUrl, testUrl.trim());
    }
  }

  int get proxiesViewMode => storage.getInt(_Keys.proxiesViewMode);
  set proxiesViewMode(int viewMode) {
    assert(viewMode >= 0 && viewMode <= 1, 'viewMode must be 0 or 1'); // 0: grid, 1: list
    storage.setInt(_Keys.proxiesViewMode, viewMode);
  }

  /// 代理分组内节点的排序方式,默认保持订阅配置的原始顺序
  ProxiesSortMode get proxiesSortMode =>
      ProxiesSortMode.fromString(storage.getString(_Keys.proxiesSortMode));
  set proxiesSortMode(ProxiesSortMode sortMode) {
    storage.setString(_Keys.proxiesSortMode, sortMode.mode);
  }

  /// 关闭窗口时是否最小化到系统托盘(默认开启)。仅桌面端生效。
  bool get minimizeToTray => storage.getBool(_Keys.minimizeToTray, defaultValue: true);
  set minimizeToTray(bool value) => storage.setBool(_Keys.minimizeToTray, value);

  /// 下载订阅时是否跳过 HTTPS 证书校验(默认关闭)。
  /// 用于兜底订阅站点证书链不完整等场景,开启后流量可被窃听,
  /// 仅建议用户在确认站点可信时临时开启。
  bool get allowInsecureConnections => storage.getBool(_Keys.allowInsecureConnections);
  set allowInsecureConnections(bool value) =>
      storage.setBool(_Keys.allowInsecureConnections, value);

  /// 退出程序时是否保持代理开启(默认关闭,即退出时停止代理)。
  /// 仅 Windows 生效:代理由 clash_sing_service 系统服务托管,
  /// 退出 App 默认会一并停止;开启后退出时保留后台运行。
  bool get keepProxyOnExit => storage.getBool(_Keys.keepProxyOnExit);
  set keepProxyOnExit(bool value) => storage.setBool(_Keys.keepProxyOnExit, value);

  /// 启动时是否自动检查新版本(默认开启)。
  /// 仅在发现新版本时弹窗提醒,检查失败完全静默。
  bool get autoCheckUpdate => storage.getBool(_Keys.autoCheckUpdate, defaultValue: true);
  set autoCheckUpdate(bool value) => storage.setBool(_Keys.autoCheckUpdate, value);

  /// 上次运行时的构建号(来自 PubspecReader.buildNumber)。
  /// null = 从未记录(首次安装或早于引入本键的版本),
  /// 供"一次性结构迁移"判定:与当前 buildNumber 不一致即需要跑迁移。
  int? get lastRunVersion {
    if (!storage.allKeys.contains(_Keys.lastRunVersion)) return null;
    return storage.getInt(_Keys.lastRunVersion);
  }

  set lastRunVersion(int version) => storage.setInt(_Keys.lastRunVersion, version);

  /// 应用版本号
  // String? get appVersion => storage.getString(_Keys.appVersion);
  // set appVersion(String? version) {
  //   if (version == null || version.trim().isEmpty) {
  //     storage.removeValue(_Keys.appVersion);
  //   } else {
  //     storage.setString(_Keys.appVersion, version.trim());
  //   }
  // }
}

class _Keys {
  static const String themeMode = 'theme_mode';
  static const String appLanguage = 'app_language';
  static const String logLevel = 'proxy_log';
  static const String userAgent = 'user_agent';
  static const String testUrl = 'test_url';
  static const String proxiesViewMode = 'proxies_view_mode';
  static const String proxiesSortMode = 'proxies_sort_mode';
  static const String minimizeToTray = 'minimize_to_tray';
  static const String allowInsecureConnections = 'allow_insecure_connections';
  static const String autoCheckUpdate = 'auto_check_update';
  static const String keepProxyOnExit = 'keep_proxy_on_exit';
  static const String lastRunVersion = 'last_run_version';
  // static const String appVersion = 'app_version';
}

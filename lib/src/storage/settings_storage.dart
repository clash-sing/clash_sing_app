import 'dart:convert';

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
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

  /// 上次连接时用的节点、代理组、出站模式。未连接时主页用它们写「连接后使用」。
  ///
  /// 记的是哪个订阅下的：换了订阅或删了订阅以后，旧订阅的节点不能再拿出来写。
  ///
  /// 节点可以没有：这个订阅只用过直连时，记着的只有模式。
  ({String? node, String? group, String? mode})? lastUsedFor(int profileId) {
    if (storage.getInt(_Keys.lastProfile) != profileId) return null;
    final node = storage.getString(_Keys.lastNode);
    final mode = storage.getString(_Keys.lastMode);
    if (node == null && mode == null) return null;
    return (node: node, group: storage.getString(_Keys.lastGroup), mode: mode);
  }

  void rememberLast({required int profileId, required String node, String? group, String? mode}) {
    storage.setInt(_Keys.lastProfile, profileId);
    storage.setString(_Keys.lastNode, node);
    group == null ? storage.removeValue(_Keys.lastGroup) : storage.setString(_Keys.lastGroup, group);
    mode == null ? storage.removeValue(_Keys.lastMode) : storage.setString(_Keys.lastMode, mode);
  }

  /// 只换出站模式（节点和代理组留着）。直连模式下没有当前节点，用它记「最后用的是直连」。
  /// 记着的是别的订阅（或者什么都没记）时：换成这个订阅，只有模式，不带着别人的节点。
  void rememberLastMode({required int profileId, required String mode}) {
    if (storage.getInt(_Keys.lastProfile) != profileId) {
      storage.setInt(_Keys.lastProfile, profileId);
      storage.removeValue(_Keys.lastNode);
      storage.removeValue(_Keys.lastGroup);
    }
    storage.setString(_Keys.lastMode, mode);
  }

  /// 上次连着时，各个手动选择的代理组选着的节点（代理组 → 节点）。更新订阅时要用，见 `fetchSubscription`；
  /// 没有连接时读不到内核里的，用这一份。只给最后记的那个订阅的，问别的订阅时为空：内核里的不是它的。
  /// [releaseSelectedOutbounds] 以后、下一次记下之前，问哪个订阅都为空。
  Map<String, String> selectedOutboundsFor(int profileId) =>
      (_selectedOutbounds?.profile == profileId ? everSelectedOutboundsFor(profileId) : null) ?? const {};

  /// 同上，不是最后记的那个订阅也给：换回来时要接着用原来选着的。没有记过时为 null。
  Map<String, String>? everSelectedOutboundsFor(int profileId) => _selectedOutbounds?.selected[profileId];

  void rememberSelectedOutbounds(int profileId, Map<String, String> selected) =>
      _saveSelectedOutbounds(profileId, {...?_selectedOutbounds?.selected, profileId: selected});

  /// 更新订阅时不再看选着的节点，各个订阅的记录留着。
  void releaseSelectedOutbounds() => _saveSelectedOutbounds(0, _selectedOutbounds?.selected ?? const {});

  /// 删掉订阅时调用。
  void forgetSelectedOutbounds(int profileId) {
    if (_selectedOutbounds case (:final profile, :final selected)) {
      _saveSelectedOutbounds(profile, {...selected}..remove(profileId));
    }
  }

  /// [profile] 是最后记的那个订阅，0 是没有。
  ({int profile, Map<int, Map<String, String>> selected})? get _selectedOutbounds {
    final saved = storage.getString(_Keys.selectedOutbounds);
    if (saved == null) return null;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    return (
      profile: json['profile'] as int,
      selected: {
        for (final MapEntry(:key, :value) in (json['selected'] as Map<String, dynamic>).entries)
          int.parse(key): (value as Map).cast<String, String>(),
      },
    );
  }

  void _saveSelectedOutbounds(int profile, Map<int, Map<String, String>> selected) {
    final json = jsonEncode({
      'profile': profile,
      'selected': {for (final MapEntry(:key, :value) in selected.entries) '$key': value},
    });
    if (json != storage.getString(_Keys.selectedOutbounds)) storage.setString(_Keys.selectedOutbounds, json);
  }

  /// 从旧版本升级时已有的订阅：接着共用内核原来那一份缓存，后加的各有各的（见 `MergeSingboxConfig`）。
  /// 没有记过时为 null。
  Set<int>? get sharedCacheProfiles => switch (storage.getString(_Keys.sharedCacheProfiles)) {
    final String saved => (jsonDecode(saved) as List).cast<int>().toSet(),
    null => null,
  };
  set sharedCacheProfiles(Set<int> ids) => storage.setString(_Keys.sharedCacheProfiles, jsonEncode([...ids]));

  /// 0 是多列（手机上是双列），1 是单列。没设过时：手机和平板默认多列；鼠标操作的平台默认单列
  /// （一行里有名字、类型、延迟，是桌面上列表的样子）。
  int get proxiesViewMode => storage.getInt(_Keys.proxiesViewMode, defaultValue: isDesktopPlatform ? 1 : 0);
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

  /// 桌面窗口上次（没最大化时）的位置和尺寸 [bounds]，逻辑像素，和当时窗口的缩放 [scale]
  /// （逻辑像素按它换算成物理像素）。两者存在同一个值里，一次写入。下次打开照着开（见 restoredWindowBounds）。
  ({Rect bounds, double scale})? get windowBounds {
    final parts = storage.getString(_Keys.windowBounds)?.split(',');
    if (parts == null || parts.length != 5) return null;
    final v = parts.map(double.tryParse).toList();
    if (v.any((x) => x == null) || v[4]! <= 0) return null;
    return (bounds: Rect.fromLTWH(v[0]!, v[1]!, v[2]!, v[3]!), scale: v[4]!);
  }

  set windowBounds(({Rect bounds, double scale})? w) => w == null
      ? storage.removeValue(_Keys.windowBounds)
      : storage.setString(
          _Keys.windowBounds,
          '${w.bounds.left},${w.bounds.top},${w.bounds.width},${w.bounds.height},${w.scale}',
        );

  /// 桌面窗口上次关掉时是不是最大化的。
  bool get windowMaximized => storage.getBool(_Keys.windowMaximized);
  set windowMaximized(bool value) => storage.setBool(_Keys.windowMaximized, value);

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

  /// 有没有成功连上过。没连上过时主页底板上常驻一句「按右下角的电源键连接」；
  /// 连上过一次就不再常驻（见 `PowerHintHost`）。
  bool get everConnected => storage.getBool(_Keys.everConnected);
  set everConnected(bool value) => storage.setBool(_Keys.everConnected, value);

  /// 主页的出口 IP 是否遮蔽（截图分享时不露出地址）。默认显示。
  bool get hideExitIp => storage.getBool(_Keys.hideExitIp);
  set hideExitIp(bool value) => storage.setBool(_Keys.hideExitIp, value);

  /// 启动时是否自动检查新版本(默认开启)。
  /// 仅在发现新版本时弹窗提醒,检查失败完全静默。
  bool get autoCheckUpdate => storage.getBool(_Keys.autoCheckUpdate, defaultValue: true);
  set autoCheckUpdate(bool value) => storage.setBool(_Keys.autoCheckUpdate, value);

  /// 上次启动时自动检查更新成功的本地日期（`localDayKey`），同一天不再自动检查。
  String? get lastAutoUpdateCheckDay => storage.getString(_Keys.lastAutoUpdateCheckDay);
  set lastAutoUpdateCheckDay(String day) => storage.setString(_Keys.lastAutoUpdateCheckDay, day);

  /// 安卓：后台更新写进了新的订阅内容，内核还没有用上。内核用上以后清掉；进程中途被系统结束时
  /// 留着，由下一次后台更新或打开 App 时补做（见 background_subscription_update.dart）。
  bool get backgroundUpdateUnapplied => storage.getBool(_Keys.backgroundUpdateUnapplied);
  set backgroundUpdateUnapplied(bool value) => storage.setBool(_Keys.backgroundUpdateUnapplied, value);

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
  static const String lastAutoUpdateCheckDay = 'last_auto_update_check_day';
  static const String backgroundUpdateUnapplied = 'background_update_unapplied';
  static const String hideExitIp = 'hide_exit_ip';
  static const String everConnected = 'ever_connected';
  static const String keepProxyOnExit = 'keep_proxy_on_exit';
  static const String lastRunVersion = 'last_run_version';
  static const String lastProfile = 'last_profile';
  static const String lastNode = 'last_node';
  static const String lastGroup = 'last_group';
  static const String lastMode = 'last_mode';
  static const String selectedOutbounds = 'selected_outbounds_by_profile';
  static const String sharedCacheProfiles = 'shared_cache_profiles';
  static const String windowBounds = 'window_bounds';
  static const String windowMaximized = 'window_maximized';
  // static const String appVersion = 'app_version';
}

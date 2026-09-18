import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/utils/locale_extensions.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 精简设置页：主题/语言/允许不安全连接/日志级别+入口/版本信息。
/// 分应用代理、全局设置、追加规则不进 TV 入口（见设计文档）。
class SettingsPageTv extends ConsumerStatefulWidget {
  const SettingsPageTv({super.key});

  @override
  ConsumerState<SettingsPageTv> createState() => _SettingsPageTvState();
}

class _SettingsPageTvState extends ConsumerState<SettingsPageTv> {
  var singBoxVersion = 'unknown';

  @override
  void initState() {
    super.initState();
    Future(() async {
      singBoxVersion = await FlutterSingBox().getSingBoxVersion();
      if (mounted) setState(() {});
    });
  }

  /// 主题模式文案（照抄 mobile 版 _getThemeString）
  String _getThemeString(BuildContext context, ThemeMode themeMode) {
    switch (themeMode) {
      case ThemeMode.light:
        return S.of(context).themeLight;
      case ThemeMode.dark:
        return S.of(context).themeDark;
      case ThemeMode.system:
        return S.of(context).systemDefault;
    }
  }

  /// 语言文案（照抄 mobile 版 _getLocaleString 逻辑）
  String _getLocaleString(BuildContext context, Locale? locale) {
    if (locale == null) {
      return S.of(context).systemDefault;
    } else if (locale.languageCode == 'en') {
      return S.of(context).english;
    } else if (locale.languageCode == 'zh' && locale.scriptCode == 'Hant') {
      return S.of(context).traditionalChinese;
    } else if (locale.languageCode == 'zh') {
      return S.of(context).simplifiedChinese;
    } else {
      return locale.toLanguageTag();
    }
  }

  /// 通用 TV 选项对话框：TvListItem 列表，激活即关闭弹窗并回调所选值。
  /// 选项弹窗逐项可聚焦，遥控器方向键移动、OK 键确认。
  Future<void> _showOptionsDialog<T>(
    BuildContext context, {
    required String title,
    required List<(String, T)> options,
    required void Function(T value) onPick,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        // 固定宽度保证 TV 远距可读；选项多时（日志级别 9 项）纵向滚动，
        // 方向键移动焦点经框架的 ScrollAware 策略自动滚入可视区
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == options.length - 1 ? 0 : 12,
                    ),
                    child: TvListItem(
                      title: Text(options[i].$1),
                      onActivate: () {
                        Navigator.pop(dialogContext);
                        onPick(options[i].$2);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 主题选择：弹窗选完写入 themeProvider（notifier 内部写 MMKV）
  void _pickTheme(BuildContext context) {
    _showOptionsDialog<ThemeMode>(
      context,
      title: S.of(context).chooseTheme,
      options: [
        for (final e in ThemeMode.values) (_getThemeString(context, e), e),
      ],
      onPick: (mode) => ref.read(themeProvider.notifier).setThemeMode(mode),
    );
  }

  /// 语言选择：null 表示跟随系统（notifier 内部清空 MMKV 键）
  void _pickLocale(BuildContext context) {
    _showOptionsDialog<Locale?>(
      context,
      title: S.of(context).chooseLanguage,
      options: [
        (S.of(context).systemDefault, null),
        for (final e in S.supportedLocales) (e.getLanguageLabel(context), e),
      ],
      onPick: (locale) => ref.read(localeProvider.notifier).setLocale(locale),
    );
  }

  /// 日志级别选择：弹窗选项含「默认」（null，清除存储键）
  void _pickLogLevel(BuildContext context) {
    _showOptionsDialog<LogLevel?>(
      context,
      title: S.of(context).logLevel,
      options: [
        (S.of(context).defaultValue, null),
        for (final e in LogLevel.values) (e.name, e),
      ],
      onPick: _applyLogLevel,
    );
  }

  /// 写入日志级别；已有订阅时触发配置重载使其立即生效（同 mobile 版逻辑）
  void _applyLogLevel(LogLevel? level) {
    SettingsStorage().logLevel = level;
    if (ref.read(stateWrapperVMProvider).hasProfile) {
      ref
          .read(stateWrapperVMProvider.notifier)
          .onSelectSubscription(ref.read(stateWrapperVMProvider).profileId);
    }
    setState(() {});
  }

  /// 切换允许不安全连接：写存储并同步网络层（同 mobile 版逻辑）
  void _toggleInsecure() {
    final value = !SettingsStorage().allowInsecureConnections;
    SettingsStorage().allowInsecureConnections = value;
    // 同步到网络层:badCertificateCallback 每次握手时读取,即时生效
    DioClient().allowBadCertificates = value;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _group(context, S.of(context).theme, [
            TvSettingTile(
              key: const ValueKey('tv-setting-theme'),
              title: S.of(context).appTheme,
              subtitle: _getThemeString(context, themeMode),
              trailing: const Icon(Icons.chevron_right),
              onActivate: () => _pickTheme(context),
            ),
          ]),
          _group(context, S.of(context).language, [
            TvSettingTile(
              key: const ValueKey('tv-setting-locale'),
              title: S.of(context).appLanguage,
              subtitle: _getLocaleString(context, locale),
              trailing: const Icon(Icons.chevron_right),
              onActivate: () => _pickLocale(context),
            ),
          ]),
          _group(context, S.of(context).advancedConfiguration, [
            TvSettingTile(
              key: const ValueKey('tv-setting-insecure'),
              title: S.of(context).allowInsecureTitle,
              subtitle: S.of(context).allowInsecureSubtitle,
              // 开关仅作状态展示，激活统一走卡片（遥控器 OK 与点击同路径）
              trailing: IgnorePointer(
                child: Switch(
                  value: SettingsStorage().allowInsecureConnections,
                  onChanged: (_) {},
                ),
              ),
              onActivate: _toggleInsecure,
            ),
          ]),
          _group(context, S.of(context).logs, [
            TvSettingTile(
              key: const ValueKey('tv-setting-view-log'),
              title: S.of(context).proxyLogs,
              trailing: const Icon(Icons.chevron_right),
              onActivate: () => context.push(AppRouter.log),
            ),
            TvSettingTile(
              key: const ValueKey('tv-setting-log'),
              title: S.of(context).logLevel,
              subtitle:
                  SettingsStorage().logLevel?.name ?? S.of(context).defaultValue,
              trailing: const Icon(Icons.chevron_right),
              onActivate: () => _pickLogLevel(context),
            ),
          ]),
          _group(context, S.of(context).version, [
            // 纯展示条目：不传 onActivate 即不可聚焦，方向遍历自动跳过
            TvSettingTile(
              key: const ValueKey('tv-setting-version-singbox'),
              title: 'sing-box',
              subtitle: singBoxVersion,
            ),
            TvSettingTile(
              key: const ValueKey('tv-setting-version-app'),
              title: 'Clash Sing',
              subtitle: PubspecReader().version,
            ),
          ]),
        ],
      ),
    );
  }

  /// 分组：标题 titleMedium + primary（同 mobile _buildGroup 视觉）；
  /// 条目本身已是 TV 卡片，不再套 Card/Divider
  Widget _group(BuildContext context, String header, List<Widget> children) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              header,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          for (final child in children)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

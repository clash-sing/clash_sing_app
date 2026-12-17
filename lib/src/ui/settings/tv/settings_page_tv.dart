import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/locale_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 设置页：只放会去改的几样——主题、语言，加一个「进阶配置」入口和版本信息。
///
/// 不常改的（允许不安全连接、Clash 模式、端口、节点排序、日志等级、看日志）收进进阶配置页，
/// 从入口推入，按返回键回到这里（焦点回到入口）。分应用代理、全局设置、追加规则不进 TV。
///
/// 能按的设置是面板色的一行；版本这类只能看的直接写在页面上，不带底色。
class SettingsPageTv extends StatefulWidget {
  const SettingsPageTv({super.key});

  @override
  State<SettingsPageTv> createState() => _SettingsPageTvState();
}

class _SettingsPageTvState extends State<SettingsPageTv> {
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

  /// 主题选择：弹窗选完写入 themeProvider（notifier 内部写 MMKV）
  void _pickTheme(BuildContext context) {
    _showOptionsDialog<ThemeMode>(
      context,
      title: S.of(context).chooseTheme,
      options: [
        for (final e in ThemeMode.values) (_getThemeString(context, e), e),
      ],
      current: context.read<SettingsCubit>().state.themeMode,
      onPick: (mode) => context.read<SettingsCubit>().updateThemeMode(mode),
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
      current: context.read<SettingsCubit>().state.locale,
      onPick: (locale) => context.read<SettingsCubit>().updateLocale(locale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>().state;
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).settings),
      body: ListView(
        // 底部多留一些，最后一项不贴着屏幕底边
        padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.pageX, TvStyle.pageBottom),
        children: [
          // 和手机设置页一样：主题和语言合成「外观与语言」一组
          _group(context, S.of(context).appearanceAndLanguage, [
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-theme'),
                  radius: r,
                  title: S.of(context).appTheme,
                  subtitle: _getThemeString(context, settings.themeMode),
                  trailing: _chevron,
                  onActivate: () => _pickTheme(context),
                ),
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-locale'),
                  radius: r,
                  title: S.of(context).appLanguage,
                  subtitle: _getLocaleString(context, settings.locale),
                  trailing: _chevron,
                  onActivate: () => _pickLocale(context),
                ),
          ]),
          _group(context, null, [
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-advanced'),
                  radius: r,
                  title: S.of(context).advancedConfiguration,
                  trailing: _chevron,
                  onActivate: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const _AdvancedSettingsPageTv()),
                  ),
                ),
          ]),
          _infoGroup(context, S.of(context).version, [
            // 纯展示条目：不可聚焦，方向遍历自动跳过
            TvInfoRow(
              key: const ValueKey('tv-setting-version-singbox'),
              title: 'sing-box',
              value: singBoxVersion,
            ),
            TvInfoRow(
              key: const ValueKey('tv-setting-version-app'),
              title: 'Clash Sing',
              value: PubspecReader().version,
            ),
          ]),
        ],
      ),
    );
  }
}

/// 进阶配置：不常改的设置。从设置页推入（在设置这一页自己的导航栈里），按返回键回设置页。
/// 打开时焦点落在第一项（节点排序）上；会降低安全性的「允许不安全连接」排在最后，
/// 进来随手按一下确认键不会碰到它。
class _AdvancedSettingsPageTv extends StatefulWidget {
  const _AdvancedSettingsPageTv();

  @override
  State<_AdvancedSettingsPageTv> createState() => _AdvancedSettingsPageTvState();
}

class _AdvancedSettingsPageTvState extends State<_AdvancedSettingsPageTv> {
  /// 日志级别选择：弹窗选项含「默认」（null，清除存储键）
  void _pickLogLevel(BuildContext context) {
    _showOptionsDialog<LogLevel?>(
      context,
      title: S.of(context).logLevel,
      options: [
        (S.of(context).defaultValue, null),
        for (final e in LogLevel.values) (e.name, e),
      ],
      current: SettingsStorage().logLevel,
      onPick: _applyLogLevel,
    );
  }

  /// 写入日志级别；已有订阅时触发配置重载使其立即生效（同 mobile 版逻辑）
  void _applyLogLevel(LogLevel? level) {
    SettingsStorage().logLevel = level;
    if (sl<ProfileCubit>().state.profileId > 0) {
      final profileCubit = sl<ProfileCubit>();
      profileCubit.select(profileCubit.state.profileId);
    }
    setState(() {});
  }

  /// 节点排序：节点页按这里选的方式排列（排序存在 SettingsStorage，节点页每次重画时读取）
  void _pickSort(BuildContext context) {
    _showOptionsDialog<ProxiesSortMode>(
      context,
      title: S.of(context).sortBy,
      options: [
        for (final mode in ProxiesSortMode.values) (_sortLabel(context, mode), mode),
      ],
      current: SettingsStorage().proxiesSortMode,
      onPick: (mode) {
        SettingsStorage().proxiesSortMode = mode;
        setState(() {});
      },
    );
  }

  /// Clash 模式显示名（照抄 mobile 版 clash_mode_switch 的 getLabel：
  /// rule/global/direct/block 复用现有 l10n 文案，未知模式原样展示）
  String _clashModeLabel(BuildContext context, String mode) {
    final m = mode.toLowerCase();
    if (m == ClashMode.rule.toLowerCase()) return S.of(context).rule;
    if (m == ClashMode.global.toLowerCase()) return S.of(context).global;
    if (m == ClashMode.direct.toLowerCase()) return S.of(context).direct;
    if (m == ClashMode.block.toLowerCase()) return S.of(context).block;
    return mode;
  }

  /// Clash 模式选择：弹窗选项来自内核返回的模式列表（照抄 mobile 版
  /// clash_mode_switch 遍历 clientClashMode.modes 的逻辑），选中调
  /// setClashMode，当前模式经 clashModeStream 回推自动刷新副标题
  void _pickClashMode(BuildContext context, ClientClashMode clashMode) {
    _showOptionsDialog<String>(
      context,
      title: S.of(context).clashMode,
      options: [
        for (final mode in clashMode.modes) (_clashModeLabel(context, mode), mode),
      ],
      current: clashMode.currentMode,
      onPick: (mode) {
        // 与 mobile 版一致：当前模式不重复下发
        if (mode != clashMode.currentMode) {
          sl<VpnBloc>().add(VpnClashModeChanged(mode));
        }
      },
    );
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
    // 内核运行中时才有值（clash API 连接后才回推模式列表）
    final clashMode = context.select<VpnBloc, ClientClashMode?>(
      (bloc) => bloc.state.clashMode,
    );
    final insecure = SettingsStorage().allowInsecureConnections;
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).advancedConfiguration),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.pageX, TvStyle.pageBottom),
        children: [
          _group(context, S.of(context).outbounds, [
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-sort'),
                  radius: r,
                  autofocus: true,
                  title: S.of(context).sortBy,
                  subtitle: _sortLabel(context, SettingsStorage().proxiesSortMode),
                  trailing: _chevron,
                  onActivate: () => _pickSort(context),
                ),
            // Clash 模式：可用性与 mobile 版一致——仅内核运行时可切换。内核未运行时
            // clashMode stream 无数据，这一项改成下面的一行读数（按不了的不带底色、不进拼块）
            if (clashMode != null)
              (r) => TvSettingTile(
                    key: const ValueKey('tv-setting-clash-mode'),
                    radius: r,
                    title: S.of(context).clashMode,
                    subtitle: _clashModeLabel(context, clashMode.currentMode),
                    trailing: _chevron,
                    onActivate: () => _pickClashMode(context, clashMode),
                  ),
          ]),
          // 和手机设置页的「日志」组同样两项、同样的顺序
          _group(context, S.of(context).logs, [
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-view-log'),
                  radius: r,
                  title: S.of(context).proxyLogs,
                  trailing: _chevron,
                  onActivate: () => context.push(AppRouter.log),
                ),
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-log'),
                  radius: r,
                  title: S.of(context).logLevel,
                  subtitle: SettingsStorage().logLevel?.name ?? S.of(context).defaultValue,
                  trailing: _chevron,
                  onActivate: () => _pickLogLevel(context),
                ),
          ]),
          // 只能看的读数排在最后一个能按的项前面：列表只滚到拿焦点的项，排在它后面的读数滚不出来
          _infoGroup(context, null, [
            if (clashMode == null)
              TvInfoRow(
                key: const ValueKey('tv-setting-clash-mode'),
                title: S.of(context).clashMode,
                value: S.of(context).serviceNotRunning,
              ),
            // 端口只读展示：数据来源同 mobile 端 global_settings 的端口项
            // （CsSettingsStorage().mixedPort 存储配置值，merge 时注入 mixed
            // inbound），TV 端无修改入口故仅展示
            TvInfoRow(
              key: const ValueKey('tv-setting-ports'),
              title: S.of(context).port,
              value: '${CsSettingsStorage().mixedPort}',
            ),
          ]),
          _group(context, null, [
            (r) => TvSettingTile(
                  key: const ValueKey('tv-setting-insecure'),
                  radius: r,
                  title: S.of(context).allowInsecureTitle,
                  // 开着的时候写现在的后果（报警红），和手机一样：这个开关不会自己关
                  subtitle: insecure ? S.of(context).allowInsecureOnNote : S.of(context).allowInsecureSubtitle,
                  alarm: insecure,
                  // 开关仅作状态展示，激活统一走卡片（遥控器 OK 与点击同路径）
                  trailing: CsSwitch(value: insecure),
                  onActivate: _toggleInsecure,
                ),
          ]),
        ],
      ),
    );
  }
}

const Widget _chevron = Icon(CsIcons.chevronRight, size: 26);

/// 排序项文案（与手机版 _sortLabel 相同的 S key）
String _sortLabel(BuildContext context, ProxiesSortMode mode) => switch (mode) {
  ProxiesSortMode.def => S.of(context).sortDefault,
  ProxiesSortMode.name => S.of(context).sortByName,
  ProxiesSortMode.delay => S.of(context).sortByDelay,
};

/// 通用 TV 选项对话框：TvListItem 列表，激活即关闭弹窗并回调所选值。
/// 选项弹窗逐项可聚焦，遥控器方向键移动、OK 键确认；打开时焦点落在现在用的那一项上
/// （都不是时落在第一项上），确认键直接按下去等于不改。
Future<void> _showOptionsDialog<T>(
  BuildContext context, {
  required String title,
  required List<(String, T)> options,
  required void Function(T value) onPick,
  T? current,
}) {
  final currentIndex = options.indexWhere((o) => o.$2 == current);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      // 固定宽度保证 TV 远距可读；选项多时（日志级别 9 项）纵向滚动，
      // 方向键移动焦点经框架的 ScrollAware 策略自动滚入可视区
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          // 选项拼成一组拼块（和手机的选项面板一样）
          child: TvTileColumn(tiles: [
            for (var i = 0; i < options.length; i++)
              (r) => TvListItem(
                    radius: r,
                    title: Text(options[i].$1),
                    // 现在用的那一项：深蓝底（和手机的选项一样）
                    selected: i == currentIndex,
                    autofocus: i == (currentIndex < 0 ? 0 : currentIndex),
                    onActivate: () {
                      Navigator.pop(dialogContext);
                      onPick(options[i].$2);
                    },
                  ),
          ]),
        ),
      ),
    ),
  );
}

/// 组名：一行小号的次要色粗体（同手机设置页的组名）。
Widget _header(BuildContext context, String header) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 0, 8),
      child: Semantics(
        header: true,
        child: Text(
          header,
          style: TextStyle(fontSize: TvStyle.label, fontWeight: FontWeight.w700, color: AppTone.of(context).mut),
        ),
      ),
    );

/// 一组能按的设置：拼成一组拼块（见 [TvTileColumn]）。组和组之间隔 [TvStyle.gap]。
/// [header] 为空时不写组名（这一组只有一项，或页面标题已经说明了它是什么）。
Widget _group(BuildContext context, String? header, List<Widget Function(BorderRadius radius)> tiles) {
  return Padding(
    padding: const EdgeInsets.only(bottom: TvStyle.gap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null) _header(context, header),
        TvTileColumn(tiles: tiles),
      ],
    ),
  );
}

/// 一组只能看的读数：没有底色，不拼块。
Widget _infoGroup(BuildContext context, String? header, List<Widget> rows) {
  return Padding(
    padding: const EdgeInsets.only(bottom: TvStyle.gap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null) _header(context, header),
        ...rows,
      ],
    ),
  );
}

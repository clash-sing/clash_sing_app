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
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_list_edge.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_option_row.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/locale_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 设置页：TV 上能改的设置都在这一页，按组名分开，不再分出「进阶配置」一层。
///
/// 值少的选项（主题、语言、节点排序、出站模式、日志等级）在行内改：左右键挪到要的那个，
/// 按确认键就换了，不弹对话框（见 [TvOptionRow]）。打开时焦点落在主题这一行现在用的那个上。
/// 分应用代理、全局设置、追加规则不进 TV。
///
/// 能按的设置是面板色的一行；端口、版本这类只能看的直接写在页面上，不带底色，
/// 排在最后一个能按的项前面（列表只滚到拿焦点的项，排在它后面的读数滚不出来）。
/// 会降低安全性的「允许不安全连接」排在最后。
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

  /// 写入日志级别；已有订阅时触发配置重载使其立即生效（同 mobile 版逻辑）
  void _applyLogLevel(LogLevel? level) {
    if (level == SettingsStorage().logLevel) return;
    SettingsStorage().logLevel = level;
    if (sl<ProfileCubit>().state.profileId > 0) {
      final profileCubit = sl<ProfileCubit>();
      profileCubit.select(profileCubit.state.profileId);
    }
    setState(() {});
  }

  /// 节点排序：节点页按这里选的方式排列（排序存在 SettingsStorage，节点页每次重画时读取）
  void _applySort(ProxiesSortMode mode) {
    SettingsStorage().proxiesSortMode = mode;
    setState(() {});
  }

  /// 出站模式显示名（照抄 mobile 版 clash_mode_switch 的 getLabel：
  /// rule/global/direct/block 复用现有 l10n 文案，未知模式原样展示）
  String _clashModeLabel(BuildContext context, String mode) {
    final m = mode.toLowerCase();
    if (m == ClashMode.rule.toLowerCase()) return S.of(context).rule;
    if (m == ClashMode.global.toLowerCase()) return S.of(context).global;
    if (m == ClashMode.direct.toLowerCase()) return S.of(context).direct;
    if (m == ClashMode.block.toLowerCase()) return S.of(context).block;
    return mode;
  }

  /// 列表里和当前模式对应的那一项。内核给的当前模式和列表里的写法可能大小写不同
  /// （如 Rule / rule），同 mobile 版 clash_mode_switch 按小写比较
  String _currentClashMode(ClientClashMode clashMode) {
    final current = clashMode.currentMode.toLowerCase();
    return clashMode.modes.firstWhere((m) => m.toLowerCase() == current, orElse: () => clashMode.currentMode);
  }

  /// 切换出站模式：选项来自内核返回的模式列表，当前模式经 VpnBloc 回推后刷新
  void _pickClashMode(ClientClashMode clashMode, String mode) {
    // 与 mobile 版一致：当前模式不重复下发
    if (mode.toLowerCase() != clashMode.currentMode.toLowerCase()) {
      sl<VpnBloc>().add(VpnClashModeChanged(mode));
    }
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
    final l10n = S.of(context);
    final settings = context.watch<SettingsCubit>().state;
    // 内核运行中时才有值（clash API 连接后才回推模式列表）。列表为空时按不了，
    // 内核却在运行，写「服务未运行」不对：同 mobile 版，这一项不显示
    final clashMode = context.select<VpnBloc, ClientClashMode?>(
      (bloc) => bloc.state.clashMode,
    );
    final canPickMode = clashMode != null && clashMode.modes.isNotEmpty;
    final insecure = SettingsStorage().allowInsecureConnections;
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: l10n.settings),
      // 不用按需建的列表：上下键只能走到已经建好的项。行内选值折行、字号放大时，
      // 最后一项会落在按需建的范围以外，一路按下键走不到它。设置项不多，一次全建好
      body: SingleChildScrollView(
        // 底部多留一些，最后一项不贴着屏幕底边
        padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.pageX, TvStyle.pageBottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 和手机设置页一样：主题和语言合成「外观与语言」一组
            _group(context, l10n.appearanceAndLanguage, [
              (r) => TvListEdge(
                    first: true,
                    child: TvOptionRow<ThemeMode>(
                      key: const ValueKey('tv-setting-theme'),
                      radius: r,
                      autofocus: true,
                      title: l10n.appTheme,
                      options: [
                        for (final e in ThemeMode.values) (_getThemeString(context, e), e),
                      ],
                      value: settings.themeMode,
                      onPick: (mode) => context.read<SettingsCubit>().updateThemeMode(mode),
                    ),
                  ),
              // null 表示跟随系统（cubit 内部清空存储键）
              (r) => TvOptionRow<Locale?>(
                    key: const ValueKey('tv-setting-locale'),
                    radius: r,
                    title: l10n.appLanguage,
                    options: [
                      (l10n.systemDefault, null),
                      for (final e in S.supportedLocales) (e.getLanguageLabel(context), e),
                    ],
                    value: settings.locale,
                    onPick: (locale) => context.read<SettingsCubit>().updateLocale(locale),
                  ),
            ]),
            _group(context, l10n.outbounds, [
              (r) => TvOptionRow<ProxiesSortMode>(
                    key: const ValueKey('tv-setting-sort'),
                    radius: r,
                    title: l10n.sortBy,
                    options: [
                      for (final mode in ProxiesSortMode.values) (_sortLabel(context, mode), mode),
                    ],
                    value: SettingsStorage().proxiesSortMode,
                    onPick: _applySort,
                  ),
              // 出站模式：可用性与 mobile 版一致——仅内核运行时可切换。内核未运行时
              // 这一项改成下面的一行读数（按不了的不带底色、不进拼块）
              if (canPickMode)
                (r) => TvOptionRow<String>(
                      key: const ValueKey('tv-setting-clash-mode'),
                      radius: r,
                      title: l10n.clashMode,
                      options: [
                        for (final mode in clashMode.modes) (_clashModeLabel(context, mode), mode),
                      ],
                      value: _currentClashMode(clashMode),
                      onPick: (mode) => _pickClashMode(clashMode, mode),
                    ),
            ]),
            // 和手机设置页的「日志」组同样两项、同样的顺序
            _group(context, l10n.logs, [
              (r) => TvSettingTile(
                    key: const ValueKey('tv-setting-view-log'),
                    radius: r,
                    title: l10n.proxyLogs,
                    onActivate: () => context.push(AppRouter.log),
                  ),
              // 「默认」（null）清除存储键；LogLevel.name 为大写缩写，同 mobile 版下拉
              (r) => TvOptionRow<LogLevel?>(
                    key: const ValueKey('tv-setting-log'),
                    radius: r,
                    title: l10n.tvLogLevel,
                    options: [
                      (l10n.defaultValue, null),
                      for (final e in LogLevel.values) (e.name, e),
                    ],
                    value: SettingsStorage().logLevel,
                    onPick: _applyLogLevel,
                  ),
            ]),
            // 纯展示条目：不可聚焦，方向遍历自动跳过
            _infoGroup(context, null, [
              if (clashMode == null)
                TvInfoRow(
                  key: const ValueKey('tv-setting-clash-mode'),
                  title: l10n.clashMode,
                  value: l10n.serviceNotRunning,
                ),
              // 端口只读展示：数据来源同 mobile 端 global_settings 的端口项
              // （CsSettingsStorage().mixedPort 存储配置值，merge 时注入 mixed
              // inbound），TV 端无修改入口故仅展示
              TvInfoRow(
                key: const ValueKey('tv-setting-ports'),
                title: l10n.port,
                value: '${CsSettingsStorage().mixedPort}',
              ),
            ]),
            _infoGroup(context, l10n.version, [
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
            // 组名同手机：证书校验失败的提示里写的是「设置 → 进阶配置」
            _group(context, l10n.advancedConfiguration, [
              (r) => TvListEdge(
                    last: true,
                    child: TvSettingTile(
                      key: const ValueKey('tv-setting-insecure'),
                      radius: r,
                      title: l10n.allowInsecureTitle,
                      // 开着的时候写现在的后果（报警红），和手机一样：这个开关不会自己关
                      subtitle: insecure ? l10n.allowInsecureOnNote : l10n.allowInsecureSubtitle,
                      alarm: insecure,
                      // 开关仅作状态展示，激活统一走卡片（遥控器 OK 与点击同路径）
                      trailing: CsSwitch(value: insecure),
                      onActivate: _toggleInsecure,
                    ),
                  ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// 排序项文案（与手机版 _sortLabel 相同的 S key）
String _sortLabel(BuildContext context, ProxiesSortMode mode) => switch (mode) {
  ProxiesSortMode.def => S.of(context).sortDefault,
  ProxiesSortMode.name => S.of(context).sortByName,
  ProxiesSortMode.delay => S.of(context).sortByDelay,
};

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

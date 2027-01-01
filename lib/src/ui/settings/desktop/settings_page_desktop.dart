import 'dart:math' as math;

import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/settings/desktop/setting_field.dart';
import 'package:clash_sing_app/src/ui/settings/mobile/shortcuts_sheet.dart';
import 'package:clash_sing_app/src/ui/settings/settings_options.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 鼠标操作的平台上的设置页：全部设置排成一页。窗口宽到放得下两栏时分成左右两栏
/// （左边连接、订阅的默认值、外观与语言，右边桌面、日志、关于），否则一栏。
///
/// 没有「全局设置」这一层：代理模式在最上面，点一下就能换；端口、User-Agent、测试 URL
/// 在行里直接改。附加规则和日志在侧栏里，这里不重复。
class SettingsPageDesktop extends StatefulWidget {
  const SettingsPageDesktop({super.key});

  /// 一组卡片最宽这么多：再宽，左边的名字和右边的值隔得太远，对不上是哪一行。
  static const double maxWidth = 760;

  /// 一栏至少这么宽才分两栏：再窄，输入框和名字挤在一起。
  static const double minColumnWidth = 520;

  /// 两栏之间的空。
  static const double columnGap = 24;

  @override
  State<SettingsPageDesktop> createState() => _SettingsPageDesktopState();
}

class _SettingsPageDesktopState extends State<SettingsPageDesktop> {
  /// 卡片到内容面的边：和订阅、规则两页表格的行底色同一条线。
  static const double _edge = DesktopLook.blockEdge;

  /// 放标题的地方到内容面的边：标题自己再往里 [PageTitle.edgeInset]，它的字和别的页一样落在
  /// [DesktopLook.textEdge]。
  static const double _titleStart = _edge - PageTitle.edgeInset;

  String? _singBoxVersion;

  /// 正在检查更新：这一行不能再点，图标在转。
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadSingBoxVersion();
  }

  Future<void> _loadSingBoxVersion() async {
    final version = await FlutterSingBox().getSingBoxVersion();
    if (mounted) setState(() => _singBoxVersion = version);
  }

  Future<void> _checkUpdate() async {
    void done() {
      if (mounted) setState(() => _checkingUpdate = false);
    }

    setState(() => _checkingUpdate = true);
    try {
      await checkForUpdatesAndNotify(context, userTriggered: true, onFound: done);
    } finally {
      done();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final isMacOS = defaultTargetPlatform == TargetPlatform.macOS;
    final settings = context.watch<SettingsCubit>().state;
    final global = context.watch<GlobalSettingsCubit>().state;
    final (connected, actualPort) = context.select(
      (VpnBloc b) => b.state.proxyState is ProxyStarted
          ? (true, CsSettingsStorage().effectiveMixedPort)
          : (false, null),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
            const gap = SettingsPageDesktop.columnGap;
            final room = box.maxWidth - _edge * 2;
            final two = room >= SettingsPageDesktop.minColumnWidth * 2 + gap;
            final width = math.min(two ? (room - gap) / 2 : room, SettingsPageDesktop.maxWidth);
            // 长值的输入框一样宽；窄的时候跟着收，名字放得下
            final fieldWidth = math.min(300.0, (width - _Group.inset * 2) * 0.45);
            final start = [
              if (isWindows || isMacOS)
                _Group(
                  title: l10n.settingsConnection,
                  rows: _connection(
                    l10n,
                    global,
                    connected: connected,
                    actualPort: actualPort,
                    isWindows: isWindows,
                    isMacOS: isMacOS,
                  ),
                ),
              _Group(
                title: l10n.settingsSubscriptionDefaults,
                rows: _subscriptions(l10n, global, fieldWidth),
              ),
              _Group(title: l10n.appearanceAndLanguage, rows: _appearance(l10n, settings)),
            ];
            final end = [
              _Group(
                title: l10n.desktopSection,
                rows: _desktop(l10n, isWindows: isWindows, isMacOS: isMacOS),
              ),
              _Group(title: l10n.logs, rows: _logs(l10n)),
              _Group(title: l10n.about, rows: _about(l10n)),
            ];
            Widget column(List<Widget> groups) => SizedBox(
              width: width,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: groups),
            );
            // 滚动区占满整个宽度，滚动条在窗口边上；内容靠侧栏
            return SingleChildScrollView(
              key: const ValueKey('settings-list'),
              padding: const EdgeInsetsDirectional.fromSTEB(_titleStart, 12, _edge, 24),
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: width + _edge - _titleStart, child: PageTitle(title: l10n.settings)),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: _edge - _titleStart),
                      // 一栏和两栏只换排列的方向，部件树不变：拖动窗口跨过分栏的宽度时，输了一半的字还在
                      child: Flex(
                        direction: two ? Axis.horizontal : Axis.vertical,
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [column(start), const SizedBox(width: gap), column(end)],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _connection(
    S l10n,
    GlobalSettingsState state, {
    required bool connected,
    required int? actualPort,
    required bool isWindows,
    required bool isMacOS,
  }) {
    // 填的端口被占用时内核换一个用；记录的是最近一次连接的，没连接时不写
    final actual = connected ? actualPort : null;
    final notes = {ProxyMode.tun: l10n.proxyModeTunNote, ProxyMode.systemProxy: l10n.proxyModeSystemProxyNote};
    final names = {ProxyMode.tun: l10n.proxyModeTun, ProxyMode.systemProxy: l10n.proxyModeSystemProxy};
    return [
      if (isWindows)
        _ChoiceRow(
          title: l10n.proxyMode,
          note: notes[state.proxyMode],
          value: names[state.proxyMode]!,
          onPick: (anchor) async {
            final cubit = context.read<GlobalSettingsCubit>();
            final picked = await showChoiceSheet<ProxyMode>(
              context,
              anchor: anchor,
              title: l10n.proxyMode,
              options: [for (final MapEntry(:key, :value) in names.entries) (key, value)],
              notes: notes,
              selected: cubit.state.proxyMode,
            );
            // 选的还是现在这个就不动：已连接时换模式会让内核重载
            if (picked != null && picked.$1 != cubit.state.proxyMode) await cubit.updateProxyMode(picked.$1);
          },
        ),
      SettingField(
        fieldKey: const ValueKey('settings-port'),
        title: isMacOS ? l10n.localProxyPort : l10n.systemProxyPort,
        note: actual == null || actual == state.mixedPort ? null : l10n.systemProxyPortActual('$actual'),
        value: '${state.mixedPort}',
        // 放得下 5 位数字和靠右的「已保存」
        width: deskExtent(context, 120),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
        normalize: (text) => switch (int.tryParse(text)) {
          final port? when port >= 1024 && port <= 65535 => '$port',
          _ => null,
        },
        invalidText: l10n.systemProxyPortInvalid,
        onSave: (text) => context.read<GlobalSettingsCubit>().updateMixedPort(int.parse(text)),
      ),
    ];
  }

  List<Widget> _subscriptions(S l10n, GlobalSettingsState state, double fieldWidth) {
    final cubit = context.read<GlobalSettingsCubit>();
    final insecure = SettingsStorage().allowInsecureConnections;
    return [
      SettingField(
        fieldKey: const ValueKey('settings-user-agent'),
        title: l10n.userAgent,
        note: l10n.userAgentNote,
        value: state.userAgent,
        hint: state.defaultUserAgent,
        width: fieldWidth,
        onSave: cubit.updateUserAgent,
      ),
      SettingField(
        fieldKey: const ValueKey('settings-test-url'),
        title: l10n.testUrl,
        note: l10n.testUrlNote,
        value: state.testUrl,
        hint: state.defaultTestUrl,
        width: fieldWidth,
        keyboardType: TextInputType.url,
        normalize: GlobalSettingsCubit.normalizeTestUrl,
        invalidText: l10n.testUrlInvalid,
        onSave: cubit.updateTestUrl,
      ),
      _SwitchRow(
        title: l10n.allowInsecure,
        // 开着的时候写现在的后果，用报警红：这个开关不会自己关
        note: insecure ? l10n.allowInsecureOnNote : l10n.allowInsecureNote,
        alarm: insecure,
        value: insecure,
        onTap: () => setState(SettingsOptions.toggleAllowInsecure),
      ),
    ];
  }

  List<Widget> _appearance(S l10n, SettingsState settings) {
    return [
      _ChoiceRow(
        title: l10n.appTheme,
        value: SettingsOptions.themeLabel(l10n, settings.themeMode),
        onPick: (anchor) => SettingsOptions.pickTheme(context, anchor: anchor),
      ),
      _ChoiceRow(
        title: l10n.appLanguage,
        value: SettingsOptions.localeLabel(l10n, settings.locale),
        onPick: (anchor) => SettingsOptions.pickLocale(context, anchor: anchor),
      ),
    ];
  }

  List<Widget> _desktop(S l10n, {required bool isWindows, required bool isMacOS}) {
    final storage = SettingsStorage();
    return [
      if (isWindows || isMacOS)
        ListenableBuilder(
          listenable: AutoStartService.instance.changes,
          builder: (context, _) => _SwitchRow(
            title: l10n.launchAtLoginTitle,
            note: l10n.launchAtLoginSubtitle,
            value: AutoStartService.instance.isEnabled,
            onTap: () async {
              final service = AutoStartService.instance;
              final turnOn = !service.isEnabled;
              await (turnOn ? service.enable() : service.disable());
              if (!context.mounted) return;
              setState(() {});
              // 在系统设置里关掉过的登录项，App 自己打不开，要用户去那里允许
              if (isMacOS && turnOn && !service.isEnabled) {
                SnackBarUtil.showError(
                  l10n.launchAtLoginNotAllowed,
                  context: context,
                  // 要照着去系统设置里找：用出错提示最长的时间（中文字少，按字数算的不够）
                  duration: const Duration(seconds: 8),
                );
              }
            },
          ),
        ),
      _SwitchRow(
        // macOS 上常驻的图标在菜单栏
        title: isMacOS ? l10n.minimizeToMenuBarTitle : l10n.minimizeToTrayTitle,
        value: storage.minimizeToTray,
        onTap: () => setState(() => storage.minimizeToTray = !storage.minimizeToTray),
      ),
      if (isWindows || isMacOS)
        _SwitchRow(
          title: l10n.keepProxyOnExitTitle,
          note: l10n.keepProxyOnExitSubtitle,
          value: storage.keepProxyOnExit,
          onTap: () => setState(() => storage.keepProxyOnExit = !storage.keepProxyOnExit),
        ),
      _ActionRow(
        key: const ValueKey('settings-shortcuts'),
        title: l10n.keyboardShortcuts,
        icon: CsIcons.chevronRight,
        onTap: () => showShortcutsSheet(context),
      ),
    ];
  }

  List<Widget> _logs(S l10n) => [
    _ChoiceRow(
      title: l10n.logLevel,
      value: SettingsOptions.logLevelLabel(l10n),
      onPick: (anchor) async {
        await SettingsOptions.pickLogLevel(context, anchor: anchor);
        if (mounted) setState(() {});
      },
    ),
  ];

  List<Widget> _about(S l10n) {
    final storage = SettingsStorage();
    return [
      _ActionRow(
        title: 'Clash Sing ${PubspecReader().version}',
        action: _checkingUpdate ? l10n.checkingUpdate : l10n.checkUpdate,
        icon: CsIcons.refresh,
        spinning: _checkingUpdate,
        onTap: _checkingUpdate ? null : _checkUpdate,
      ),
      _SwitchRow(
        title: l10n.autoCheckUpdateTitle,
        value: storage.autoCheckUpdate,
        onTap: () => setState(() => storage.autoCheckUpdate = !storage.autoCheckUpdate),
      ),
      _ActionRow(
        title: l10n.officialSite,
        icon: CsIcons.openInNew,
        onTap: () => launchUrl(Uri.parse(PubspecReader().homepage)),
      ),
      _ActionRow(
        title: l10n.helpDocs,
        icon: CsIcons.openInNew,
        onTap: () => launchUrl(Uri.parse(helpHomeUrl(Localizations.localeOf(context)))),
      ),
      _ActionRow(
        title: 'sing-box ${_singBoxVersion ?? ''}',
        action: l10n.projectHomepage,
        icon: CsIcons.openInNew,
        onTap: () => launchUrl(Uri.parse(SettingsOptions.singBoxHomepage)),
      ),
    ];
  }
}

/// 一组设置：组名在上面，下面一块圆角卡片，卡片里一行一项，行与行之间一条缩进到字的细线。
///
/// 卡片没有阴影，只靠一点底色（[DesktopLook.group]）和内容面分开。鼠标停着的底色铺满一行，
/// 被卡片的圆角裁住；第一行、最后一行的焦点框也跟着卡片的角。
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  /// 卡片里的字到卡片的左右两边；右边的控件也对齐在这里。组名和行里的字在同一条竖线上。
  static const double inset = 16;

  /// 卡片的圆角。
  static const double radius = 10;

  /// 一行最矮这么高（默认字号下，见 [deskExtent]）：只有名字的行和带一行说明的行一样高。
  static const double rowHeight = 57;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final theme = Theme.of(context);
    const corner = Radius.circular(radius);
    return Theme(
      data: theme.copyWith(
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        // 卡片本身已经比内容面深一点：停着的底色比别处的（[DesktopLook.hover]）浓一些才看得出
        hoverColor: DesktopLook.fill(tone).withValues(alpha: 0.7),
        // 焦点只用外面一圈框表示
        focusColor: Colors.transparent,
        listTileTheme: theme.listTileTheme.copyWith(
          dense: true,
          // 有没有说明都一样高；名字和说明作为一块在行里垂直居中
          minTileHeight: deskExtent(context, rowHeight),
          minVerticalPadding: 8,
          // 右边的字和左边的名字同一套字样；不给的话框架用小标签的字样，字距偏大
          leadingAndTrailingTextStyle: theme.listTileTheme.titleTextStyle,
          titleTextStyle: theme.listTileTheme.titleTextStyle?.copyWith(fontWeight: FontWeight.w400),
          subtitleTextStyle: theme.listTileTheme.subtitleTextStyle?.copyWith(fontSize: AppType.s12),
          contentPadding: const EdgeInsets.symmetric(horizontal: inset),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(inset, 24, inset, 8),
            // 小标题和下面每一行各是各的：读屏时不连成一个按钮
            child: Semantics(
              container: true,
              header: true,
              child: Text(
                title,
                style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: tone.ink),
              ),
            ),
          ),
          Material(
            key: const ValueKey('settings-card'),
            color: DesktopLook.group(tone),
            borderRadius: const BorderRadius.all(corner),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: inset),
                      child: SizedBox(
                        key: const ValueKey('settings-line'),
                        height: 1,
                        child: ColoredBox(color: tone.track),
                      ),
                    ),
                  _cell(
                    row,
                    BorderRadius.vertical(
                      top: i == 0 ? corner : Radius.zero,
                      bottom: i == rows.length - 1 ? corner : Radius.zero,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 一行：停着的底色和焦点框的形状跟着它在卡片里的位置，第一行、最后一行带着卡片的圆角。
  Widget _cell(Widget row, BorderRadius shape) => Semantics(
    container: true,
    child: Material(
      type: MaterialType.transparency,
      borderRadius: shape,
      clipBehavior: Clip.antiAlias,
      // 输入框有自己的焦点框，整行不再画一圈
      child: row is SettingField ? row : FocusOutline(radius: shape, child: row),
    ),
  );
}

/// 几个里选一个：现在的值在右边，点了在原地出菜单。
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.title, required this.value, required this.onPick, this.note});

  final String title;
  final String? note;
  final String value;
  final Future<void> Function(BuildContext anchor) onPick;

  @override
  Widget build(BuildContext context) => ListTile(
    title: settingLabel(context, title, note == null ? null : Text(note!)),
    trailing: _Trailing(text: value, icon: CsIcons.expandMore),
    onTap: () => onPick(context),
  );
}

/// 一个开关，整行能点。
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.value, required this.onTap, this.note, this.alarm = false});

  final String title;
  final String? note;

  /// 说明用报警红。
  final bool alarm;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    title: settingLabel(
      context,
      title,
      note == null
          ? null
          : Text(
              note!,
              style: alarm ? TextStyle(color: AppTone.of(context).bad, fontWeight: FontWeight.w600) : null,
            ),
    ),
    trailing: CsSwitch(value: value),
    onTap: onTap,
  );
}

/// 点了做一件事或打开一个地方：右边写是什么事，图标是去哪里。
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.action,
    this.spinning = false,
  });

  final String title;
  final String? action;
  final IconData icon;
  final bool spinning;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: _Trailing(text: action, icon: icon, spinning: spinning),
    onTap: onTap,
  );
}

/// 一行右边的字和图标。图标都占一样宽，看得见的右边和输入框、开关对齐在一条线上。
class _Trailing extends StatelessWidget {
  const _Trailing({required this.icon, this.text, this.spinning = false});

  final String? text;
  final IconData icon;
  final bool spinning;

  static const double _size = 20;

  /// 图标的框里，图形右边空着多少：各个图标不一样，不挪的话看起来都比输入框、开关缩进去一截。
  static double _blank(IconData icon) => switch (icon) {
    CsIcons.expandMore => 5,
    CsIcons.chevronRight => 7,
    CsIcons.refresh => 3,
    CsIcons.openInNew => 2.5,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (text case final text?) ...[
          Text(
            text,
            style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w400, color: tone.ink),
          ),
          const SizedBox(width: 4),
        ],
        Transform.translate(
          offset: Offset(_blank(icon), 0),
          child: SizedBox(
            width: _size,
            child: SpinWhile(
              active: spinning,
              child: Icon(icon, size: _size, color: tone.mut),
            ),
          ),
        ),
      ],
    );
  }
}

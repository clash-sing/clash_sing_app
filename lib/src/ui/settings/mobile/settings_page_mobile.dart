// 注意：flutter_sing_box 也导出了一个同名 Platform 类（inbound.dart），
// 直接 `show Platform` 会与之冲突，故这里用 `as io` 前缀消歧义。
import 'dart:io' as io show Platform;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/ui/global_settings/mobile/global_settings_page_mobile.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/settings/mobile/shortcuts_sheet.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:clash_sing_app/src/utils/locale_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPageMobile extends StatefulWidget {
  const SettingsPageMobile({super.key, this.detailPane});

  /// 鼠标操作的平台、窗口够宽时右边那一栏。不给就是全局设置；测试里换成占位。
  final Widget? detailPane;

  @override
  State<SettingsPageMobile> createState() => _SettingsPageMobileState();
}

class _SettingsPageMobileState extends State<SettingsPageMobile> {
  static const singBoxHomepage = "https://sing-box.sagernet.org";
  static const singBoxRepo = "https://github.com/SagerNet/sing-box";
  var singBoxVersion = "unknown";

  /// 「检查更新」进行中标记:置位后菜单项禁用并显示进度圈
  var _checkingUpdate = false;

  /// 手动触发检查更新,期间显示加载状态
  Future<void> _onCheckUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      await checkForUpdatesAndNotify(context, userTriggered: true);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  void initState() {
    super.initState();
    Future(() async {
      singBoxVersion = await FlutterSingBox().getSingBoxVersion();
      if (mounted) {
        setState(() {});
      }
    });
  }

  final _listKey = GlobalKey();
  final _detailKey = GlobalKey();

  String _getThemeString(ThemeMode themeMode) {
    switch (themeMode) {
      case ThemeMode.light:
        return S.of(context).themeLight;
      case ThemeMode.dark:
        return S.of(context).themeDark;
      case ThemeMode.system:
        return S.of(context).systemDefault;
    }
  }

  String _getLocaleString(Locale? locale) {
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

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsCubit>().state;
    final themeMode = settings.themeMode;
    final locale = settings.locale;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
          // 鼠标操作的平台、在桌面主框架里、放得下两栏：全局设置直接排在右边，不用点进去
          final two = isDesktopPlatform && DesktopShellScope.has(context) && box.maxWidth >= 720;
          // 平板横屏：同样这些组排两栏，不拉成一长列
          final columns = touchShellOf(context) && box.maxWidth >= shellTwoPaneMin;
          final title = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14 - PageTitle.edgeInset),
            child: PageTitle(title: S.of(context).settings),
          );
          // 和使用有关的几组；平板横屏时是左栏
          final first = <Widget>[
            // 主题和语言各只有一条：合成一组，不让组名和条目重复（「主题」下面只有「应用主题」）
            _buildGroup(
              context,
              header: S.of(context).appearanceAndLanguage,
              children: [
                _choiceRow(
                  title: S.of(context).appTheme,
                  value: _getThemeString(themeMode),
                  onPick: (anchor) async {
                    // await 前捕获 Cubit 引用，避免跨 async gap 使用 context
                    final settingsCubit = context.read<SettingsCubit>();
                    final picked = await showChoiceSheet<ThemeMode>(
                      context,
                      anchor: anchor,
                      title: S.of(context).chooseTheme,
                      options: [
                        for (final e in ThemeMode.values)
                          (e, _getThemeString(e)),
                      ],
                      selected: themeMode,
                    );
                    if (picked != null) {
                      settingsCubit.updateThemeMode(picked.$1);
                    }
                  },
                ),
                _choiceRow(
                  title: S.of(context).appLanguage,
                  value: _getLocaleString(locale),
                  onPick: (anchor) async {
                    final settingsCubit = context.read<SettingsCubit>();
                    final picked = await showChoiceSheet<Locale?>(
                      context,
                      anchor: anchor,
                      title: S.of(context).chooseLanguage,
                      options: [
                        (null, S.of(context).systemDefault),
                        for (final e in S.supportedLocales)
                          (e, e.getLanguageLabel(context)),
                      ],
                      selected: locale,
                    );
                    // 没选就关掉时不动；选「跟随系统」时值是 null
                    if (picked != null) settingsCubit.updateLocale(picked.$1);
                  },
                ),
              ],
            ),
            // 「桌面」分组：仅在桌面平台（Windows/Linux/macOS）显示
            if (io.Platform.isWindows ||
                io.Platform.isLinux ||
                io.Platform.isMacOS)
              _buildGroup(
                context,
                header: S.of(context).desktopSection,
                children: [
                  ListTile(
                    key: const ValueKey('settings-shortcuts'),
                    title: Text(S.of(context).keyboardShortcuts),
                    // 打开的是一张一览，不是原地展开：不用向下的箭头
                    trailing: _go(context),
                    onTap: () => showShortcutsSheet(context),
                  ),
                  ListTile(
                    title: Text(S.of(context).minimizeToTrayTitle),
                    subtitle: Text(S.of(context).minimizeToTraySubtitle),
                    trailing: CsSwitch(value: SettingsStorage().minimizeToTray),
                    // 整块能点：点一下拨开关
                    onTap: () {
                      final value = !SettingsStorage().minimizeToTray;
                      SettingsStorage().minimizeToTray = value;
                      setState(() {});
                    },
                  ),
                  if (io.Platform.isWindows)
                    ListTile(
                      title: Text(S.of(context).launchAtLoginTitle),
                      subtitle: Text(S.of(context).launchAtLoginSubtitle),
                      trailing: CsSwitch(value: AutoStartService.instance.isEnabled),
                      // 整块能点：点一下拨开关
                      onTap: () async {
                        final value = !AutoStartService.instance.isEnabled;
                        await (value
                            ? AutoStartService.instance.enable()
                            : AutoStartService.instance.disable());
                        if (mounted) setState(() {});
                      },
                    ),
                  if (io.Platform.isWindows || io.Platform.isMacOS)
                    ListTile(
                      title: Text(S.of(context).keepProxyOnExitTitle),
                      subtitle: Text(S.of(context).keepProxyOnExitSubtitle),
                      trailing: CsSwitch(value: SettingsStorage().keepProxyOnExit),
                      // 整块能点：点一下拨开关
                      onTap: () {
                        final value = !SettingsStorage().keepProxyOnExit;
                        SettingsStorage().keepProxyOnExit = value;
                        setState(() {});
                      },
                    ),
                ],
              ),
            _buildGroup(
              context,
              header: S.of(context).advancedConfiguration,
              children: [
                if (io.Platform.isAndroid)
                  ListTile(
                    title: Text(S.of(context).splitTunneling),
                    trailing: _go(context),
                    onTap: () {
                      context.push(AppRouter.splitTunneling);
                    },
                  ),
                // 手机上规则不占底部栏，从这里进。桌面的侧栏里有它，不重复
                if (MobileShellScope.has(context))
                  ListTile(
                    key: const ValueKey('settings-append-rules'),
                    title: Text(S.of(context).appendRules),
                    trailing: _go(context),
                    onTap: () {
                      context.push(AppRouter.settingsAppendRules);
                    },
                  ),
                if (!two)
                ListTile(
                  key: const ValueKey('settings-global'),
                  title: Text(S.of(context).globalSettings),
                  trailing: _go(context),
                  onTap: () {
                    context.push(AppRouter.globalSettings);
                  },
                ),
                ListTile(
                  title: Text(S.of(context).allowInsecureTitle),
                  // 开着的时候不再写「什么时候该开」，写现在的后果，用报警红：这个开关不会自己关，
                  // 开了忘了关，所有订阅下载都不校验证书
                  subtitle: SettingsStorage().allowInsecureConnections
                      ? Text(
                          S.of(context).allowInsecureOnNote,
                          style: TextStyle(color: AppTone.of(context).bad, fontWeight: FontWeight.w600),
                        )
                      : Text(S.of(context).allowInsecureSubtitle),
                  trailing: CsSwitch(value: SettingsStorage().allowInsecureConnections),
                  // 整块能点：点一下拨开关
                  onTap: () {
                    final value = !SettingsStorage().allowInsecureConnections;
                    SettingsStorage().allowInsecureConnections = value;
                    // 同步到网络层:badCertificateCallback 每次握手时读取,即时生效
                    DioClient().allowBadCertificates = value;
                    setState(() {});
                  },
                ),
              ],
            ),

            _buildGroup(
              context,
              header: S.of(context).logs,
              children: [
                // 桌面主框架里日志是侧栏的一项：同一件事只留一个入口
                if (!DesktopShellScope.has(context))
                ListTile(
                  title: Text(S.of(context).proxyLogs),
                  trailing: _go(context),
                  onTap: () => context.push(AppRouter.log),
                ),
                _choiceRow(
                  title: S.of(context).logLevel,
                  value: SettingsStorage().logLevel?.name ?? S.of(context).defaultValue,
                  onPick: (anchor) async {
                    final picked = await showChoiceSheet<LogLevel?>(
                      context,
                      anchor: anchor,
                      title: S.of(context).logLevel,
                      options: [
                        (null, S.of(context).defaultValue),
                        for (final e in LogLevel.values) (e, e.name),
                      ],
                      selected: SettingsStorage().logLevel,
                    );
                    if (picked == null) return;
                    SettingsStorage().logLevel = picked.$1;
                    // 桌面上常驻的那一份日志：马上按新的级别收，不等下一次连接
                    if (isDesktopPlatform) DesktopLog.cubit.refreshLevels();
                    if (sl<ProfileCubit>().state.profileId > 0) {
                      final profileCubit = sl<ProfileCubit>();
                      profileCubit.select(profileCubit.state.profileId);
                    }
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),

          ];
          // 内核和应用自己的信息；平板横屏时是右栏
          final second = <Widget>[
            _buildGroup(
              context,
              header: "sing-box",
              children: [
                ListTile(
                  title: Text(S.of(context).projectHomepage),
                  subtitle: const Text(singBoxHomepage),
                  trailing: _out(context),
                  onTap: () {
                    launchUrl(Uri.parse(singBoxHomepage));
                  },
                ),
                ListTile(
                  title: Text(S.of(context).repositoryUrl),
                  subtitle: const Text(singBoxRepo),
                  trailing: _out(context),
                  onTap: () {
                    launchUrl(Uri.parse(singBoxRepo));
                  },
                ),
              ],
            ),
            // 版本号是读数：直接写在页面上，不放进能点的拼块
            _buildNote(
              context,
              'sing-box ${S.of(context).version} $singBoxVersion',
            ),
            _buildGroup(
              context,
              header: S.of(context).about,
              children: [
                ListTile(
                  title: Text(S.of(context).homepage),
                  subtitle: Text(PubspecReader().homepage),
                  trailing: _out(context),
                  onTap: () {
                    launchUrl(Uri.parse(PubspecReader().homepage));
                  },
                ),
                ListTile(
                  title: Text(S.of(context).checkUpdate),
                  // 平时写当前版本，检查时写「正在检查」；结果用提示条或对话框给出
                  subtitle: Text(
                    _checkingUpdate
                        ? S.of(context).checkingUpdate
                        : '${S.of(context).version} ${PubspecReader().version}',
                  ),
                  trailing: SpinWhile(
                    active: _checkingUpdate,
                    child: Icon(
                      CsIcons.refresh,
                      size: 20,
                      color: AppTone.of(context).mut,
                    ),
                  ),
                  onTap: _checkingUpdate ? null : _onCheckUpdate,
                ),
                ListTile(
                  title: Text(S.of(context).autoCheckUpdateTitle),
                  subtitle: Text(S.of(context).autoCheckUpdateSubtitle),
                  trailing: CsSwitch(value: SettingsStorage().autoCheckUpdate),
                  // 整块能点：点一下拨开关
                  onTap: () {
                    final value = !SettingsStorage().autoCheckUpdate;
                    SettingsStorage().autoCheckUpdate = value;
                    setState(() {});
                  },
                ),
              ],
            ),
            _buildNote(
              context,
              'Clash Sing ${S.of(context).version} ${PubspecReader().version}',
            ),
          ];
          final list = ListView(
            key: const ValueKey('settings-list'),
            padding: EdgeInsets.only(top: 12, bottom: barClearanceOf(context)),
            children: [
              title,
              if (columns)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final groups in [first, second])
                      Expanded(
                        child: FocusTraversalGroup(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: groups),
                        ),
                      ),
                  ],
                )
              else ...[
                ...first,
                ...second,
              ],
            ],
          );
          // 窗口拖过两栏的界线时，列表（滚动位置）和右栏（正在输的字）还是原来那一份
          final keptDetail = KeyedSubtree(
            key: _detailKey,
            child: widget.detailPane ?? const GlobalSettingsPageMobile(embedded: true),
          );
          final keptList = KeyedSubtree(key: _listKey, child: list);
          // 单栏时右栏不显示，但留在树里（不占地方、不接点击）：拖回两栏时输到一半的字还在
          if (!two) {
            return Stack(
              children: [
                if (isDesktopPlatform && DesktopShellScope.has(context))
                  // 看不见的时候也不接键盘焦点
                  ExcludeFocus(child: Offstage(child: keptDetail)),
                // 平板的框架按整个页面区判断放不放得下两栏，这里扣掉侧边的安全区后可能放不下：
                // 排一栏时自己限宽
                if (touchShellOf(context) && !columns)
                  Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: shellColumnMaxWidth),
                      child: keptList,
                    ),
                  )
                else
                  keptList,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 两栏各是一组：Tab 先走完左边，再到右边
              SizedBox(width: 360, child: FocusTraversalGroup(child: keptList)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: SizedBox(width: 1, child: ColoredBox(color: AppTone.of(context).track)),
              ),
              // 右栏最宽 560：输入框拉得太长不好读
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: FocusTraversalGroup(child: keptDetail),
                  ),
                ),
              ),
            ],
          );
          },
        ),
      ),
    );
  }

  /// 「几个里选一个」的一行。手机上现在的值写在第二行，点了从底部弹面板；鼠标操作的平台上
  /// 值写在这一行右边，点了在原地出下拉菜单。
  Widget _choiceRow({
    required String title,
    required String value,
    required Future<void> Function(BuildContext anchor) onPick,
  }) => Builder(
    builder: (row) => isDesktopPlatform
        ? ListTile(
            title: Text(title),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTone.of(context).ink),
                ),
                const SizedBox(width: 2),
                _down(context),
              ],
            ),
            onTap: () => onPick(row),
          )
        : ListTile(title: Text(title), subtitle: Text(value), trailing: _down(context), onTap: () => onPick(row)),
  );

  Widget _go(BuildContext context) =>
      Icon(CsIcons.chevronRight, size: 20, color: AppTone.of(context).mut);
  Widget _down(BuildContext context) =>
      Icon(CsIcons.expandMore, size: 22, color: AppTone.of(context).mut);
  Widget _out(BuildContext context) =>
      Icon(CsIcons.openInNew, size: 18, color: AppTone.of(context).mut);

  Widget _buildNote(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, color: AppTone.of(context).mut),
    ),
  );

  /// 一组设置：小标题是文字，下面每一项是一块拼块（外角大、内角小、缝一样宽）。
  Widget _buildGroup(
    BuildContext context, {
    required String header,
    required List<Widget> children,
  }) {
    final tone = AppTone.of(context);
    return Theme(
      data: Theme.of(context).copyWith(
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        // 鼠标停在一行上、键盘焦点落在一行上都要看得出：和别的页的拼块同一个意思
        hoverColor: isDesktopPlatform ? DesktopLook.fill(tone) : AppTone.of(context).ink.withValues(alpha: 0.05),
        focusColor: AppTone.of(context).sel.withValues(alpha: 0.14),
        // 鼠标操作的平台：行矮一些
        listTileTheme: isDesktopPlatform
            ? Theme.of(context).listTileTheme.copyWith(
                dense: true,
                minTileHeight: PointerDensity.row,
                minVerticalPadding: 6,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
              // 小标题和下面每一块各是各的：读屏时不连成一个按钮
              child: Semantics(
                container: true,
                header: true,
                child: Text(
                  header,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tone.mut,
                  ),
                ),
              ),
            ),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                // 鼠标操作的平台：行没有底色，行与行之间一条细线
                isDesktopPlatform
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(height: 1, child: ColoredBox(color: tone.track)),
                      )
                    : const SizedBox(height: Tiles.gap),
              // 和拼块一样：按下缩小一点，不要水波纹
              Semantics(
                container: true,
                child: PressScale(
                  // 行没有底色时不做「按下缩小」：缩的是一块看得见的底，没有底就只剩字在抖
                  scale: isDesktopPlatform ? 1 : 0.98,
                  child: Material(
                    color: isDesktopPlatform ? Colors.transparent : tone.card,
                    borderRadius: isDesktopPlatform ? PointerDensity.rowRadius : tileRadius(index: i, count: children.length),
                    clipBehavior: Clip.antiAlias, // 让波纹不超出这一块的圆角
                    // 鼠标操作的平台：键盘聚焦到这一行时外面一圈框（行自己的焦点底色太淡，看不出）
                    child: isDesktopPlatform
                        ? FocusOutline(radius: PointerDensity.rowRadius, child: children[i])
                        : children[i],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

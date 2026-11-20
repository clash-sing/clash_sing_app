// 注意：flutter_sing_box 也导出了一个同名 Platform 类（inbound.dart），
// 直接 `show Platform` 会与之冲突，故这里用 `as io` 前缀消歧义。
import 'dart:io' as io show Platform;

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
  const SettingsPageMobile({super.key});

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
        child: ListView(
          padding: EdgeInsets.only(top: 12, bottom: barClearanceOf(context)),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14 - PageTitle.edgeInset),
              child: PageTitle(title: S.of(context).settings),
            ),
            // 主题和语言各只有一条：合成一组，不让组名和条目重复（「主题」下面只有「应用主题」）
            _buildGroup(
              context,
              header: S.of(context).appearanceAndLanguage,
              children: [
                ListTile(
                  title: Text(S.of(context).appTheme),
                  subtitle: Text(_getThemeString(themeMode)),
                  trailing: _down(context),
                  onTap: () async {
                    // await 前捕获 Cubit 引用，避免跨 async gap 使用 context
                    final settingsCubit = context.read<SettingsCubit>();
                    final picked = await showChoiceSheet<ThemeMode>(
                      context,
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
                ListTile(
                  title: Text(S.of(context).appLanguage),
                  subtitle: Text(_getLocaleString(locale)),
                  trailing: _down(context),
                  onTap: () async {
                    final settingsCubit = context.read<SettingsCubit>();
                    final picked = await showChoiceSheet<Locale?>(
                      context,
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
                    trailing: Icon(CsIcons.expandMore, size: 22, color: AppTone.of(context).mut),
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
                  if (io.Platform.isWindows)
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
                ListTile(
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
                ListTile(
                  title: Text(S.of(context).logLevel),
                  subtitle: Text(
                    SettingsStorage().logLevel?.name ??
                        S.of(context).defaultValue,
                  ),
                  trailing: _down(context),
                  onTap: () async {
                    final picked = await showChoiceSheet<LogLevel?>(
                      context,
                      title: S.of(context).logLevel,
                      options: [
                        (null, S.of(context).defaultValue),
                        for (final e in LogLevel.values) (e, e.name),
                      ],
                      selected: SettingsStorage().logLevel,
                    );
                    if (picked == null) return;
                    SettingsStorage().logLevel = picked.$1;
                    if (sl<ProfileCubit>().state.profileId > 0) {
                      final profileCubit = sl<ProfileCubit>();
                      profileCubit.select(profileCubit.state.profileId);
                    }
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),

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
          ],
        ),
      ),
    );
  }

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
        hoverColor: AppTone.of(context).ink.withValues(alpha: 0.05),
        focusColor: AppTone.of(context).sel.withValues(alpha: 0.14),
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
              if (i > 0) const SizedBox(height: Tiles.gap),
              // 和拼块一样：按下缩小一点，不要水波纹
              Semantics(
                container: true,
                child: PressScale(
                  child: Material(
                    color: tone.card,
                    borderRadius: tileRadius(index: i, count: children.length),
                    clipBehavior: Clip.antiAlias, // 让波纹不超出这一块的圆角
                    child: children[i],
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

// 注意：flutter_sing_box 也导出了一个同名 Platform 类（inbound.dart），
// 直接 `show Platform` 会与之冲突，故这里用 `as io` 前缀消歧义。
import 'dart:io' as io show Platform;

import 'package:clash_sing_app/src/ui/settings/settings_options.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

/// 手机和平板上的设置页。鼠标操作的平台有自己的一页，见 `desktop/settings_page_desktop.dart`。
class SettingsPageMobile extends StatefulWidget {
  const SettingsPageMobile({super.key});

  @override
  State<SettingsPageMobile> createState() => _SettingsPageMobileState();
}

class _SettingsPageMobileState extends State<SettingsPageMobile> {
  static const singBoxRepo = "https://github.com/SagerNet/sing-box";
  var singBoxVersion = "unknown";

  /// 「检查更新」进行中标记:置位后菜单项禁用并显示进度圈
  var _checkingUpdate = false;

  /// 手动触发检查更新,期间显示加载状态
  Future<void> _onCheckUpdate() async {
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
                  value: SettingsOptions.themeLabel(S.of(context), themeMode),
                  onTap: () => SettingsOptions.pickTheme(context),
                ),
                _choiceRow(
                  title: S.of(context).appLanguage,
                  value: SettingsOptions.localeLabel(S.of(context), locale),
                  onTap: () => SettingsOptions.pickLocale(context),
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
                // 手机上规则不占底部栏，从这里进。平板的侧栏里有它，不重复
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
                  onTap: () => setState(SettingsOptions.toggleAllowInsecure),
                ),
              ],
            ),

            _buildGroup(
              context,
              header: S.of(context).logs,
              children: [
                // 带侧栏的框架里日志是侧栏的一项：同一件事只留一个入口
                if (!DesktopShellScope.has(context))
                ListTile(
                  title: Text(S.of(context).proxyLogs),
                  trailing: _go(context),
                  onTap: () => context.push(AppRouter.log),
                ),
                _choiceRow(
                  title: S.of(context).logLevel,
                  value: SettingsOptions.logLevelLabel(S.of(context)),
                  onTap: () async {
                    await SettingsOptions.pickLogLevel(context);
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
                  subtitle: const Text(SettingsOptions.singBoxHomepage),
                  trailing: _out(context),
                  onTap: () {
                    launchUrl(Uri.parse(SettingsOptions.singBoxHomepage));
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
                  trailing: _tail(SpinWhile(
                    active: _checkingUpdate,
                    child: Icon(
                      CsIcons.refresh,
                      size: 20,
                      color: AppTone.of(context).mut,
                    ),
                  )),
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
          // 转屏、改窗口大小时列表还是原来那一份，滚到哪里不丢
          final kept = KeyedSubtree(key: _listKey, child: list);
          // 平板的框架按整个页面区判断放不放得下两栏，这里扣掉侧边的安全区后可能放不下：
          // 排一栏时自己限宽
          if (touchShellOf(context) && !columns) {
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: shellColumnMaxWidth),
                child: kept,
              ),
            );
          }
          return kept;
          },
        ),
      ),
    );
  }

  /// 「几个里选一个」的一行：现在的值写在第二行，点了从底部弹面板。
  Widget _choiceRow({required String title, required String value, required VoidCallback onTap}) =>
      ListTile(title: Text(title), subtitle: Text(value), trailing: _down(context), onTap: onTap);

  /// 行尾的图标：大小各不相同，都放在一样宽的格子中间，上下几行对着同一条线。
  Widget _tail(Widget icon) => SizedBox.square(dimension: 22, child: Center(child: icon));
  Widget _go(BuildContext context) =>
      _tail(Icon(CsIcons.chevronRight, size: 20, color: AppTone.of(context).mut));
  Widget _down(BuildContext context) =>
      _tail(Icon(CsIcons.expandMore, size: 22, color: AppTone.of(context).mut));
  Widget _out(BuildContext context) =>
      _tail(Icon(CsIcons.openInNew, size: 18, color: AppTone.of(context).mut));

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
        hoverColor: tone.ink.withValues(alpha: 0.05),
        focusColor: tone.sel.withValues(alpha: 0.14),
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

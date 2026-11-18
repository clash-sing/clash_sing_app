// 注意：flutter_sing_box 也导出了一个同名 Platform 类（inbound.dart），
// 直接 `show Platform` 会与之冲突，故这里用 `as io` 前缀消歧义。
import 'dart:io' as io show Platform;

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
      appBar: AppBar(title: Text(S.of(context).settings)),
      body: ListView(
        children: [
          _buildGroup(
            context,
            header: S.of(context).theme,
            children: [
              ListTile(
                title: Text(S.of(context).appTheme),
                subtitle: Text(_getThemeString(themeMode)),
                onTap: () async {
                  // await 前捕获 Cubit 引用，避免跨 async gap 使用 context
                  final settingsCubit = context.read<SettingsCubit>();
                  final newThemeMode = await showDialog<ThemeMode>(
                    context: context,
                    builder: (context) {
                      return SimpleDialog(
                        title: Text(S.of(context).chooseTheme),
                        children: ThemeMode.values
                            .map(
                              (e) => SimpleDialogOption(
                                onPressed: () => Navigator.pop(context, e),
                                child: Text(_getThemeString(e)),
                              ),
                            )
                            .toList(),
                      );
                    },
                  );
                  if (newThemeMode != null) {
                    settingsCubit.updateThemeMode(newThemeMode);
                  }
                },
              ),
            ],
          ),
          _buildGroup(
            context,
            header: S.of(context).language,
            children: [
              ListTile(
                title: Text(S.of(context).appLanguage),
                subtitle: Text(_getLocaleString(locale)),
                onTap: () async {
                  final settingsCubit = context.read<SettingsCubit>();
                  // 用 record 包一层：「系统默认」的值本身就是 null，
                  // 不包的话分不清「选了系统默认」和「取消对话框」
                  final choice = await showDialog<({Locale? locale})>(
                    context: context,
                    builder: (context) {
                      return SimpleDialog(
                        title: Text(S.of(context).chooseLanguage),
                        children: [
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, (locale: null)),
                            child: Text(S.of(context).systemDefault),
                          ),
                          ...S.supportedLocales.map((e) {
                            return SimpleDialogOption(
                              onPressed: () => Navigator.pop(context, (locale: e)),
                              child: Text(e.getLanguageLabel(context)),
                            );
                          }),
                        ],
                      );
                    },
                  );
                  // 取消（返回键、点遮罩）时不改动已有设置
                  if (choice != null) {
                    settingsCubit.updateLocale(choice.locale);
                  }
                },
              ),
            ],
          ),
          // 「桌面」分组：仅在桌面平台（Windows/Linux/macOS）显示
          if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS)
            _buildGroup(
              context,
              header: S.of(context).desktopSection,
              children: [
                SwitchListTile(
                  title: Text(S.of(context).minimizeToTrayTitle),
                  subtitle: Text(S.of(context).minimizeToTraySubtitle),
                  value: SettingsStorage().minimizeToTray,
                  onChanged: (value) {
                    SettingsStorage().minimizeToTray = value;
                    setState(() {});
                  },
                ),
                if (io.Platform.isWindows)
                  SwitchListTile(
                    title: Text(S.of(context).launchAtLoginTitle),
                    subtitle: Text(S.of(context).launchAtLoginSubtitle),
                    value: AutoStartService.instance.isEnabled,
                    onChanged: (value) async {
                      await (value
                          ? AutoStartService.instance.enable()
                          : AutoStartService.instance.disable());
                      if (mounted) setState(() {});
                    },
                  ),
                if (io.Platform.isWindows)
                  SwitchListTile(
                    title: Text(S.of(context).keepProxyOnExitTitle),
                    subtitle: Text(S.of(context).keepProxyOnExitSubtitle),
                    value: SettingsStorage().keepProxyOnExit,
                    onChanged: (value) {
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
                  onTap: () {
                    context.push(AppRouter.splitTunneling);
                  },
                ),
              ListTile(
                title: Text(S.of(context).globalSettings),
                onTap: () {
                  context.push(AppRouter.globalSettings);
                },
              ),
              SwitchListTile(
                title: Text(S.of(context).allowInsecureTitle),
                subtitle: Text(S.of(context).allowInsecureSubtitle),
                value: SettingsStorage().allowInsecureConnections,
                onChanged: (value) {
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
              ListTile(
                title: Row(children: [Text(S.of(context).proxyLogs)]),
                subtitle: Row(
                  children: [
                    Text('${S.of(context).logLevel}:'),
                    const SizedBox(width: 8),
                    DropdownButton<LogLevel>(
                      underline: SizedBox.shrink(),
                      style: Theme.of(context).textTheme.bodyMedium,
                      value: SettingsStorage().logLevel,
                      items:
                          LogLevel.values.toList().map((e) {
                            return DropdownMenuItem(value: e, child: Text(e.name));
                          }).toList()..insert(
                            0,
                            DropdownMenuItem(value: null, child: Text(S.of(context).defaultValue)),
                          ),
                      onChanged: (logLevel) {
                        SettingsStorage().logLevel = logLevel;
                        if (sl<ProfileCubit>().state.profileId > 0) {
                          final profileCubit = sl<ProfileCubit>();
                          profileCubit.select(profileCubit.state.profileId);
                        }
                        setState(() {});
                      },
                    ),
                  ],
                ),
                onTap: () {
                  context.push(AppRouter.log);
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
                onTap: () {
                  launchUrl(Uri.parse(singBoxHomepage));
                },
              ),
              ListTile(
                title: Text(S.of(context).repositoryUrl),
                subtitle: const Text(singBoxRepo),
                onTap: () {
                  launchUrl(Uri.parse(singBoxRepo));
                },
              ),
              ListTile(title: Text(S.of(context).version), subtitle: Text(singBoxVersion)),
            ],
          ),
          _buildGroup(
            context,
            header: S.of(context).about,
            children: [
              ListTile(
                title: Text(S.of(context).homepage),
                subtitle: Text(PubspecReader().homepage),
                onTap: () {
                  launchUrl(Uri.parse(PubspecReader().homepage));
                },
              ),
              ListTile(
                title: Text(S.of(context).checkUpdate),
                subtitle: _checkingUpdate ? Text(S.of(context).checkingUpdate) : null,
                trailing: _checkingUpdate
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                onTap: _checkingUpdate ? null : _onCheckUpdate,
              ),
              SwitchListTile(
                title: Text(S.of(context).autoCheckUpdateTitle),
                subtitle: Text(S.of(context).autoCheckUpdateSubtitle),
                value: SettingsStorage().autoCheckUpdate,
                onChanged: (value) {
                  SettingsStorage().autoCheckUpdate = value;
                  setState(() {});
                },
              ),
              ListTile(title: Text(S.of(context).version), subtitle: Text(PubspecReader().version)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(
    BuildContext context, {
    required String header,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            header,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Material/Card 的圆角边界
            margin: EdgeInsets.zero,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemBuilder: (context, index) => children[index],
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemCount: children.length,
            ),
          ),
        ],
      ),
    );
  }
}

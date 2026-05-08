import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPageMobile extends ConsumerStatefulWidget {
  const SettingsPageMobile({super.key});

  @override
  ConsumerState<SettingsPageMobile> createState() => _SettingsPageMobileState();
}

class _SettingsPageMobileState extends ConsumerState<SettingsPageMobile> {
  static const singBoxHomepage = "https://sing-box.sagernet.org";
  static const singBoxRepo = "https://github.com/SagerNet/sing-box";
  var singBoxVersion = "unknown";

  @override
  void initState() {
    super.initState();
    if (!PubspecReader().isInit) {
      Future(() async {
        singBoxVersion = await FlutterSingBox().getSingBoxVersion();
        await PubspecReader().init();
        if (mounted) {
          setState(() {});
        }
      });
    }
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
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);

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
                    ref.read(themeProvider.notifier).setThemeMode(newThemeMode);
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
                  final newLocale = await showDialog<Locale?>(
                    context: context,
                    builder: (context) {
                      return SimpleDialog(
                        title: Text(S.of(context).chooseLanguage),
                        children: [
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, null),
                            child: Text(S.of(context).systemDefault),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, appLocales[0]),
                            child: Text(S.of(context).english),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, appLocales[1]),
                            child: Text(S.of(context).simplifiedChinese),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, appLocales[2]),
                            child: Text(S.of(context).traditionalChinese),
                          ),
                        ],
                      );
                    },
                  );
                  ref.read(localeProvider.notifier).setLocale(newLocale);
                },
              ),
            ],
          ),
          _buildGroup(
            context,
            header: S.of(context).advancedConfiguration,
            children: [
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
            ],
          ),

          _buildGroup(
            context,
            header: '日志',
            children: [
              ListTile(
                title: Row(children: [Text('代理日志')]),
                subtitle: Row(
                  children: [
                    Text('级别:'),
                    const SizedBox(width: 8),
                    DropdownButton<LogLevel>(
                      underline: SizedBox.shrink(),
                      style: Theme.of(context).textTheme.bodyMedium,
                      value: SettingsStorage().logLevel,
                      items: LogLevel.values.toList().map((e) {
                        return DropdownMenuItem(value: e, child: Text(e.name));
                      }).toList()..insert(0, DropdownMenuItem(value: null, child: Text('默认'))),
                      onChanged: (logLevel) {
                        SettingsStorage().logLevel = logLevel;
                        if (ref.read(stateWrapperVMProvider).hasProfile) {
                          ref
                              .read(stateWrapperVMProvider.notifier)
                              .onSelectSubscription(ref.read(stateWrapperVMProvider).profileId);
                        }
                        setState(() {});
                      },
                      // disabledHint: Text(SettingsStorage().logLevel.toString().split('.').last),
                    ),
                  ],
                ),
                onTap: SettingsStorage().logLevel == LogLevel.off
                    ? null
                    : () {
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

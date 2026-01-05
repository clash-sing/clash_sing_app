import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/data/app_settings.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsPageMobile extends ConsumerStatefulWidget {
  const SettingsPageMobile({super.key});

  @override
  ConsumerState<SettingsPageMobile> createState() => _SettingsPageMobileState();
}

class _SettingsPageMobileState extends ConsumerState<SettingsPageMobile> {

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

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).settings),
      ),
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
                    AppSettings().themeMode = newThemeMode;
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
                subtitle: Text(locale?.toString() ?? S.of(context).systemDefault),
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
                            onPressed: () => Navigator.pop(context, const Locale('zh')),
                            child: Text(S.of(context).simplifiedChinese),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, const Locale('en')),
                            child: Text(S.of(context).english),
                          ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')),
                            child: Text(S.of(context).traditionalChinese),
                          ),
                        ],
                      );
                    },
                  );
                  ref.read(localeProvider.notifier).setLocale(newLocale);
                },
              )
            ],
          ),
          _buildGroup(
            context,
            header: "sing-box 内核",
            children: [
              const ListTile(
                title: Text("查看内核日志"),
                // onTap: () => ref.openUrl(logUrl),
              ),
              ListTile(
                title: const Text("重启内核"),
                onTap: () async {
                  // await ref.read(singboxProvider.notifier).restart();
                  // if (context.mounted) {
                  //   showSnackBar(context, "重启成功");
                  // }
                },
              ),
            ],
          ),
          _buildGroup(
            context,
            header: "关于",
            children: [
              ListTile(
                title: const Text("项目地址"),
                subtitle: const Text(
                  "https://github.com/clash-sing/clash_sing_app",
                ),
                onTap: () {
                  // ref.openUrl("https://github.com/clash-sing/clash_sing_app");
                },
              ),
              const ListTile(
                title: Text("版本"),
                subtitle: Text("0.0.1"),
              ),
            ],
          )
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
            margin: EdgeInsets.zero,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemBuilder: (context, index) => children[index],
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemCount: children.length,
            ),
          )
        ],
      ),
    );
  }
}

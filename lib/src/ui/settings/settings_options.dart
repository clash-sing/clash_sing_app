import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/utils/locale_extensions.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 设置页里每个平台都有的几项：现在的值怎么写、选了以后做什么。画成什么样由各平台的页面定。
abstract final class SettingsOptions {
  static const singBoxHomepage = 'https://sing-box.sagernet.org';

  static String themeLabel(S l10n, ThemeMode mode) => switch (mode) {
    ThemeMode.light => l10n.themeLight,
    ThemeMode.dark => l10n.themeDark,
    ThemeMode.system => l10n.systemDefault,
  };

  static String localeLabel(S l10n, Locale? locale) => switch (locale) {
    null => l10n.systemDefault,
    Locale(languageCode: 'en') => l10n.english,
    Locale(languageCode: 'zh', scriptCode: 'Hant') => l10n.traditionalChinese,
    Locale(languageCode: 'zh') => l10n.simplifiedChinese,
    _ => locale.toLanguageTag(),
  };

  static String logLevelLabel(S l10n) => SettingsStorage().logLevel?.name ?? l10n.defaultValue;

  /// [anchor] 是点的那一行：鼠标操作的平台上菜单开在它下面。别的平台从底部弹面板，不用给。
  static Future<void> pickTheme(BuildContext context, {BuildContext? anchor}) async {
    // await 前捕获 Cubit 引用，避免跨 async gap 使用 context
    final cubit = context.read<SettingsCubit>();
    final l10n = S.of(context);
    final picked = await showChoiceSheet<ThemeMode>(
      context,
      anchor: anchor,
      title: l10n.chooseTheme,
      options: [for (final e in ThemeMode.values) (e, themeLabel(l10n, e))],
      selected: cubit.state.themeMode,
    );
    if (picked != null) cubit.updateThemeMode(picked.$1);
  }

  static Future<void> pickLocale(BuildContext context, {BuildContext? anchor}) async {
    final cubit = context.read<SettingsCubit>();
    final l10n = S.of(context);
    final picked = await showChoiceSheet<Locale?>(
      context,
      anchor: anchor,
      title: l10n.chooseLanguage,
      options: [(null, l10n.systemDefault), for (final e in S.supportedLocales) (e, e.getLanguageLabel(context))],
      selected: cubit.state.locale,
    );
    // 没选就关掉时不动；选「跟随系统」时值是 null
    if (picked != null) cubit.updateLocale(picked.$1);
  }

  static Future<void> pickLogLevel(BuildContext context, {BuildContext? anchor}) async {
    final l10n = S.of(context);
    final picked = await showChoiceSheet<LogLevel?>(
      context,
      anchor: anchor,
      title: l10n.logLevel,
      options: [(null, l10n.defaultValue), for (final e in LogLevel.values) (e, e.name)],
      selected: SettingsStorage().logLevel,
    );
    if (picked == null) return;
    SettingsStorage().logLevel = picked.$1;
    // 桌面上常驻的那一份日志：马上按新的级别收，不等下一次连接
    if (isDesktopPlatform) DesktopLog.cubit.refreshLevels();
    final profileCubit = sl<ProfileCubit>();
    if (profileCubit.state.profileId > 0) profileCubit.select(profileCubit.state.profileId);
  }

  static void toggleAllowInsecure() {
    final value = !SettingsStorage().allowInsecureConnections;
    SettingsStorage().allowInsecureConnections = value;
    // 同步到网络层:badCertificateCallback 每次握手时读取,即时生效
    DioClient().allowBadCertificates = value;
  }
}

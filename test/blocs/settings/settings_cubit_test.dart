import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    // 用内存存储替换 MMKV，避免触碰平台通道
    SettingsStorage.mockInit();
  });

  test('构造时同步读取持久化主题（首帧无闪白）', () {
    SettingsStorage().themeMode = ThemeMode.dark;

    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    expect(cubit.state.themeMode, ThemeMode.dark);
  });

  test('updateThemeMode 写入存储并更新状态', () {
    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    cubit.updateThemeMode(ThemeMode.light);

    expect(cubit.state.themeMode, ThemeMode.light);
    expect(SettingsStorage().themeMode, ThemeMode.light);
  });

  test('构造时同步读取持久化语言', () {
    SettingsStorage().appLanguage = const Locale('en');

    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    expect(cubit.state.locale, const Locale('en'));
  });

  test('updateLocale(null) 清空存储与状态（跟随系统）', () {
    SettingsStorage().appLanguage = const Locale('en');
    final cubit = SettingsCubit();
    addTearDown(cubit.close);

    cubit.updateLocale(null);

    expect(cubit.state.locale, isNull);
    expect(SettingsStorage().appLanguage, isNull);
  });
}

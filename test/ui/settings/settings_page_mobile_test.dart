import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 手机端设置页的语言选择测试：
/// 1. 取消语言对话框（点遮罩）不改动已有的语言设置；
/// 2. 选「系统默认」仍然清除固定语言；
/// 3. 选某个语言会保存它。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const channel = MethodChannel('flutter_sing_box_method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getSingBoxVersion' ? '1.14.1' : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );

    final bloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(bloc.close);
    sl.registerSingleton<VpnBloc>(bloc);
    addTearDown(() => sl.unregister<VpnBloc>());
    final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: bloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()),
        ],
        child: MaterialApp(
          home: const SettingsPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  Future<void> openLanguageDialog(WidgetTester tester) async {
    await tester.tap(find.text('App language'));
    await tester.pumpAndSettle();
    expect(find.text('Choose language'), findsOneWidget);
  }

  testWidgets('取消语言对话框不改动已有的语言设置', (tester) async {
    SettingsStorage().appLanguage = const Locale('en');
    await pumpSettings(tester);
    await openLanguageDialog(tester);

    // 点对话框外的遮罩取消
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('Choose language'), findsNothing);
    expect(SettingsStorage().appLanguage, const Locale('en'));
  });

  testWidgets('语言列表用各语言自己的名称（英文界面下也能认出中文）', (tester) async {
    await pumpSettings(tester);
    await openLanguageDialog(tester);

    expect(find.widgetWithText(SimpleDialogOption, 'English'), findsOneWidget);
    expect(find.widgetWithText(SimpleDialogOption, '简体中文'), findsOneWidget);
    expect(find.widgetWithText(SimpleDialogOption, '繁體中文'), findsOneWidget);
  });

  testWidgets('选「系统默认」清除固定语言', (tester) async {
    SettingsStorage().appLanguage = const Locale('en');
    await pumpSettings(tester);
    await openLanguageDialog(tester);

    await tester.tap(find.widgetWithText(SimpleDialogOption, 'System default'));
    await tester.pumpAndSettle();

    expect(SettingsStorage().appLanguage, isNull);
  });

  testWidgets('选某个语言会保存它', (tester) async {
    await pumpSettings(tester);
    await openLanguageDialog(tester);

    await tester.tap(find.widgetWithText(SimpleDialogOption, 'English'));
    await tester.pumpAndSettle();

    expect(SettingsStorage().appLanguage, const Locale('en'));
  });
}

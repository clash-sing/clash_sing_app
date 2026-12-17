import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// 设置页按真实的字宽排：英文界面下，选项最多的日志等级那一行在 960 宽的画布上、
/// 正常字号下排成一行，不折成两行（英文的行名比中文长）。
///
/// 单独一个文件：这里载入了 App 的字体，同一个文件里别的测试按测试字体量出的宽度会变。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  Future<void> pumpSettings(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    const channel = MethodChannel('flutter_sing_box_method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getSingBoxVersion' ? '1.14.1' : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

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
          theme: tvTheme(Brightness.light, connected: false),
          locale: locale,
          home: const SettingsPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('英文界面：日志等级一行的选项在 960 宽的画布上排成一行', (tester) async {
    await pumpSettings(tester, const Locale('en'));
    final chips = find.descendant(
      of: find.byKey(const ValueKey('tv-setting-log'), skipOffstage: false),
      matching: find.byType(TvCard, skipOffstage: false),
    );
    final n = chips.evaluate().length;
    expect(n, LogLevel.values.length + 1);
    final tops = {for (var i = 0; i < n; i++) tester.getTopLeft(chips.at(i)).dy.round()};
    expect(tops, hasLength(1), reason: '选项折成了 ${tops.length} 行');
  });
}

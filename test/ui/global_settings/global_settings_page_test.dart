import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/global_settings/mobile/global_settings_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 全局设置页标签测试（Task 16）：
/// UA / 测试 URL 两项标签为「默认」语义（globalSettingsDefault* 双键）——
/// 与订阅编辑页「覆盖订阅的默认值」区的「跟随全局」回退相呼应，全局项即默认值。
void main() {
  setUp(() {
    // Cubit 构造同步读两存储，MMKV 系 mock 隔离
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  testWidgets('UA 与测试 URL 标签为默认语义', (tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final cubit = GlobalSettingsCubit(
      vpnBloc: vpnBloc,
      // 默认 UA 异步加载器注入固定值，避免测试环境触碰平台能力
      defaultUserAgentLoader: () async => 'default-UA',
    );
    addTearDown(cubit.close);

    await tester.pumpWidget(
      BlocProvider<GlobalSettingsCubit>.value(
        value: cubit,
        child: MaterialApp(
          home: const GlobalSettingsPageMobile(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(GlobalSettingsPageMobile));
    // 标签用「默认」语义键，而非旧的无前缀 userAgent / testUrl 键
    expect(
      find.text(S.of(context).globalSettingsDefaultUserAgent),
      findsOneWidget,
    );
    expect(
      find.text(S.of(context).globalSettingsDefaultTestUrl),
      findsOneWidget,
    );
  });
  testWidgets('两个输入框：聚焦时是整块一圈的框，圆角按它在这一组里的位置；输入框自己不画线', (tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final cubit = GlobalSettingsCubit(vpnBloc: vpnBloc, defaultUserAgentLoader: () async => 'default-UA');
    addTearDown(cubit.close);
    await tester.pumpWidget(
      BlocProvider<GlobalSettingsCubit>.value(
        value: cubit,
        child: MaterialApp(
          home: const GlobalSettingsPageMobile(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    for (final element in fields.evaluate()) {
      final d = (element.widget as TextField).decoration!;
      for (final b in [d.border, d.enabledBorder, d.focusedBorder]) {
        expect(b?.borderSide, anyOf(isNull, BorderSide.none), reason: '$b 画了线');
      }
      expect(d.focusedBorder, isNotNull);
    }
    final frames = tester.widgetList<FieldFrame>(find.byType(FieldFrame)).toList();
    expect(frames, hasLength(2));
    // 圆角由「这一块在整组拼块里的位置」决定
    expect(frames.first.radius, tileRadius(index: 0, count: 2));
    expect(frames.last.radius, tileRadius(index: 1, count: 2));
  });
}

import 'dart:io' as io;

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
/// 与订阅编辑页「个性化设置」区的「跟随全局」回退相呼应，全局项即默认值。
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
    // 圆角由「这一块在整组拼块里的位置」决定。组内除两个输入框外，Windows 上还有
    // 代理模式/系统代理端口两行（其他平台没有），不能假设输入框是组内第 0/1 块。
    // 从真实 widget 树取组内实际位置与块数：平台差异、以后增删行都不会让它失效。
    final groupColumn = tester.widget<Column>(
      find.ancestor(of: find.byType(FieldFrame).first, matching: find.byType(Column)).first,
    );
    final tiles = groupColumn.children.whereType<PressScale>().toList();
    final firstTile = tester.widget<PressScale>(
      find.ancestor(of: find.byType(FieldFrame).first, matching: find.byType(PressScale)).first,
    );
    final firstIndex = tiles.indexOf(firstTile);
    expect(firstIndex, greaterThanOrEqualTo(0), reason: '输入框应位于整组拼块内');
    // 第一块按其在组内的位置取圆角，第二块（相邻）同理：组首顶边大圆角、组尾底边大圆角
    expect(frames.first.radius, tileRadius(index: firstIndex, count: tiles.length));
    expect(frames.last.radius, tileRadius(index: firstIndex + 1, count: tiles.length));
  });

  // 下面三个用例只验证 Windows 专属的系统代理端口行（其他平台不渲染该项）
  testWidgets('实际端口与首选不同时显示实际值', (tester) async {
    if (!io.Platform.isWindows) return;
    CsSettingsStorage().mixedPort = 8890;
    CsSettingsStorage().effectiveMixedPort = 8899;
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
    final context = tester.element(find.byType(GlobalSettingsPageMobile));
    expect(find.text(S.of(context).systemProxyPortActual('8890', '8899')), findsOneWidget);
  });

  testWidgets('实际端口与首选相同时只显示首选值', (tester) async {
    if (!io.Platform.isWindows) return;
    CsSettingsStorage().mixedPort = 8890;
    CsSettingsStorage().effectiveMixedPort = 8890;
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
    final context = tester.element(find.byType(GlobalSettingsPageMobile));
    expect(find.text('8890'), findsOneWidget);
    // 等值时不应出现「实际」后缀文案；断言完整 l10n 文案（不依赖中文关键词），
    // 英文等任意 locale 下都有效。
    expect(find.text(S.of(context).systemProxyPortActual('8890', '8890')), findsNothing);
  });

  testWidgets('实际端口未记录时只显示首选值', (tester) async {
    if (!io.Platform.isWindows) return;
    CsSettingsStorage().mixedPort = 8890;
    CsSettingsStorage().effectiveMixedPort = null;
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
    final context = tester.element(find.byType(GlobalSettingsPageMobile));
    expect(find.text('8890'), findsOneWidget);
    // 无实际端口记录时同样不应出现「实际」后缀文案（用完整 l10n 文案断言）
    expect(find.text(S.of(context).systemProxyPortActual('8890', '8890')), findsNothing);
  });
}

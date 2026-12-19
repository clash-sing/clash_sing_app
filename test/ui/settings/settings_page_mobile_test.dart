import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/settings/mobile/settings_page_mobile.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  testWidgets('「应用主题」和「应用语言」在同一组「外观与语言」里；不再有只装一条的「主题」组和「语言」组', (tester) async {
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
          locale: const Locale('zh'),
          home: const SettingsPageMobile(),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.text('外观与语言'), findsOneWidget);
    expect(find.text('主题'), findsNothing);
    expect(find.text('语言'), findsNothing);
    final theme = find.text('应用主题'), language = find.text('应用语言');
    expect(theme, findsOneWidget);
    expect(language, findsOneWidget);
    // 两条紧挨着（中间只有拼块的缝，没有组名）
    final gap = tester.getTopLeft(find.ancestor(of: language, matching: find.byType(ListTile))).dy -
        tester.getBottomLeft(find.ancestor(of: theme, matching: find.byType(ListTile))).dy;
    expect(gap, lessThan(12));
  });

  testWidgets('「允许不安全连接」开着时副标题换成报警红的一句；关着是原来的说明', (tester) async {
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
          theme: lightTheme,
          locale: const Locale('zh'),
          home: const SettingsPageMobile(),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    final l10n = S.of(tester.element(find.byType(SettingsPageMobile)));
    const on = '已开启：所有订阅下载时不校验证书';
    expect(find.text(l10n.allowInsecureSubtitle), findsOneWidget);
    expect(find.text(on), findsNothing);
    await tester.ensureVisible(find.text(l10n.allowInsecureTitle));
    await tester.tap(find.text(l10n.allowInsecureTitle));
    await tester.pumpAndSettle();
    // 一点就开，不问
    expect(SettingsStorage().allowInsecureConnections, isTrue);
    expect(find.text(l10n.allowInsecureSubtitle), findsNothing);
    final text = tester.widget<Text>(find.text(on));
    final tone = AppTone.resolve(Brightness.light, connected: false);
    expect(text.style?.color ?? DefaultTextStyle.of(tester.element(find.text(on))).style.color, tone.bad);
    await tester.tap(find.text(l10n.allowInsecureTitle));
    await tester.pumpAndSettle();
    expect(find.text(l10n.allowInsecureSubtitle), findsOneWidget);
  });

  group('平板（触控、带侧栏的框架）上的设置页', () {
    Future<void> open(WidgetTester tester, double width) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 752);
      addTearDown(tester.view.reset);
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
            theme: lightTheme,
            locale: const Locale('zh'),
            home: const DesktopShellScope(child: SettingsPageMobile()),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    testWidgets('横屏：两栏，左边从「外观与语言」开始，右边从「sing-box」开始，上边对齐；全局设置仍是点进去', (tester) async {
      await open(tester, 1064);
      final left = tester.getRect(find.text('外观与语言')), right = tester.getRect(find.text('sing-box'));
      expect(right.top, left.top);
      expect(right.left, greaterThan(1064 / 2));
      expect(find.byKey(const ValueKey('settings-global')), findsOneWidget);
      final theme = find.ancestor(of: find.text('应用主题'), matching: find.byType(ListTile));
      expect(tester.getRect(theme).right, lessThan(1064 / 2));
    });

    testWidgets('竖屏：一栏', (tester) async {
      await open(tester, 584);
      expect(tester.getRect(find.ancestor(of: find.text('应用主题'), matching: find.byType(ListTile))).width, greaterThan(500));
    });

    testWidgets('侧边的安全区扣掉以后放不下两栏：一栏最宽 640，靠侧栏那一边，高度占满', (tester) async {
      tester.view.padding = const FakeViewPadding(right: 40);
      tester.view.viewPadding = const FakeViewPadding(right: 40);
      await open(tester, 720);
      final list = tester.getRect(find.byKey(const ValueKey('settings-list')));
      expect(list.width, 640, reason: '单栏的设置页不超过 640');
      expect(list.left, 0);
      expect(list.height, 752);
      // 比 640 窄时不受限，占满
      tester.view.physicalSize = const Size(584, 752);
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      await tester.pump();
      expect(tester.getRect(find.byKey(const ValueKey('settings-list'))).width, 584);
    });

    testWidgets('两栏和一栏之间来回换：还是同一份列表，滚到哪里不丢', (tester) async {
      await open(tester, 690);
      final list = find.byKey(const ValueKey('settings-list'));
      ScrollPosition position() =>
          tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first).position;
      tester.view.physicalSize = const Size(690, 400);
      await tester.pump();
      position().jumpTo(60);
      await tester.pump();
      final before = tester.element(list);
      for (final width in [1064.0, 690.0]) {
        tester.view.physicalSize = Size(width, 400);
        await tester.pump();
        expect(identical(tester.element(list), before), isTrue, reason: '$width');
        expect(position().pixels, 60, reason: '$width');
      }
    });
  });

  group('鼠标操作的平台上的设置页', () {
    Future<SettingsCubit> open(WidgetTester tester, {double width = 600, bool shell = false}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.reset);
      final bloc = VpnBloc(singBox: NoopFlutterSingBox());
      addTearDown(bloc.close);
      sl.registerSingleton<VpnBloc>(bloc);
      addTearDown(() => sl.unregister<VpnBloc>());
      final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: 0);
      addTearDown(profileCubit.close);
      sl.registerSingleton<ProfileCubit>(profileCubit);
      addTearDown(() => sl.unregister<ProfileCubit>());
      final settings = SettingsCubit();
      addTearDown(settings.close);
      const page = SettingsPageMobile(detailPane: SizedBox.expand(key: ValueKey('detail-stub')));
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: bloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
            BlocProvider<SettingsCubit>.value(value: settings),
          ],
          child: MaterialApp(
            theme: lightTheme,
            locale: const Locale('zh'),
            home: shell ? const DesktopShellScope(child: page) : page,
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return settings;
    }

    testWidgets('应用主题：现在的值写在这一行右边，点了在原地出下拉菜单，不从底部弹面板', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final settings = await open(tester);
        expect(find.text('系统默认'), findsWidgets);
        await tester.tap(find.text('应用主题'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNWidgets(3));
        await tester.tap(find.text('深色').last);
        await tester.pumpAndSettle();
        expect(settings.state.themeMode, ThemeMode.dark);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('窗口够宽：「全局设置」直接排在右边一栏，左边不再有进它的那一行', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width: 900, shell: true);
        expect(find.byKey(const ValueKey('detail-stub')), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-global')), findsNothing);
        final list = tester.getRect(find.byKey(const ValueKey('settings-list')));
        final detail = tester.getRect(find.byKey(const ValueKey('detail-stub')));
        expect(detail.left, greaterThanOrEqualTo(list.right));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('两栏时点应用主题：菜单的右边和这一行的右边对齐，不盖到右边一栏上', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width: 1100, shell: true);
        final list = tester.getRect(find.byKey(const ValueKey('settings-list')));
        await tester.tap(find.text('应用主题'));
        await tester.pumpAndSettle();
        final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
        expect(items, findsNWidgets(3));
        expect(tester.getRect(items.first).right, lessThanOrEqualTo(list.right));
        expect(tester.getRect(items.first).right, greaterThan(list.right - 40));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('窗口窄：还是一栏，「全局设置」是一行，点了整页打开', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width: 600, shell: true);
        expect(find.byKey(const ValueKey('detail-stub')), findsNothing);
        expect(find.byKey(const ValueKey('settings-global')), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('手机和平板：点应用主题还是从底部弹面板；宽窗口也没有右边一栏', (tester) async {
      await open(tester, width: 900, shell: true);
      expect(find.byKey(const ValueKey('detail-stub')), findsNothing);
      await tester.tap(find.text('应用主题'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  });
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_option_row.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';
import '../../helpers/tv_grow_helper.dart';
import '../../helpers/tv_min_font.dart';

/// SettingsPage 的 TV 分支测试：
/// 1. 一页放下全部设置（没有「进阶配置」这一层），不含分应用代理、全局设置；
/// 2. 值少的选项在行内改（左右键挪、确认键选），不弹对话框；进到一行时焦点落在现在用的那个上；
/// 3. 允许不安全连接开关：激活即写入 SettingsStorage 并同步 DioClient；
/// 4. 出站模式：内核运行时在行内切换，没运行时只是一行读数；
/// 5. 拼块分组。
void main() {
  // 注入 MemoryStorage,隔离 MMKV(页面读写设置项;端口显示读 cs_settings)
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  /// 强制 isTv=true 渲染 TV 形态(视口取 TV 尺度 1280x720)
  Future<void> pumpSettings(
    WidgetTester tester, {
    VpnBloc? vpnBloc,
    ProfileCubit Function(VpnBloc bloc)? makeProfileCubit,
    Size size = const Size(1280, 720),
  }) async {
    final profileCubit_ = makeProfileCubit ?? (VpnBloc b) => ProfileCubit(vpnBloc: b, initialProfileId: 0);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    // getSingBoxVersion 走 method channel,测试环境 mock 返回固定版本号
    const channel = MethodChannel('flutter_sing_box_method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'getSingBoxVersion' ? '1.14.1' : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    // 主题/语言由 SettingsCubit 提供（真实实例 + MemoryStorage 初值）
    final bloc = vpnBloc ?? VpnBloc(singBox: NoopFlutterSingBox());
    if (vpnBloc == null) addTearDown(bloc.close);
    // 页面命令与状态读取经 get_it 取 VpnBloc（与生产接线一致）
    sl.registerSingleton<VpnBloc>(bloc);
    addTearDown(() => sl.unregister<VpnBloc>());
    final profileCubit = profileCubit_(bloc);
    addTearDown(profileCubit.close);
    // 页面内部经 get_it 取 ProfileCubit（与生产接线一致）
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

  /// 某一行里写着 [label] 的那个选项
  Finder chip(String rowKey, String label) => find.ancestor(
        of: find.descendant(of: find.byKey(ValueKey(rowKey), skipOffstage: false), matching: find.text(label, skipOffstage: false)),
        matching: find.byType(TvCard),
      );
  FocusNode chipNode(WidgetTester tester, String rowKey, String label) =>
      Focus.of(tester.element(find.descendant(of: chip(rowKey, label), matching: find.byType(TvSurface), skipOffstage: false)));

  /// 进到这一行（焦点先落在现在用的那个上），再挪到写着 [label] 的选项，按确认键
  Future<void> pick(WidgetTester tester, String rowKey, String label) async {
    final current = find.descendant(
      of: find.byKey(ValueKey(rowKey), skipOffstage: false),
      matching: find.byWidgetPredicate((w) => w is TvCard && w.selected, skipOffstage: false),
    );
    Focus.of(tester.element(find.descendant(of: current, matching: find.byType(TvSurface), skipOffstage: false))).requestFocus();
    await tester.pumpAndSettle();
    chipNode(tester, rowKey, label).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
  }

  testWidgets('一页放下全部设置，没有「进阶配置」这一层；不含分应用代理、全局设置', (tester) async {
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));

    expect(find.byKey(const ValueKey('tv-setting-advanced')), findsNothing);
    for (final key in [
      'tv-setting-theme',
      'tv-setting-locale',
      'tv-setting-sort',
      'tv-setting-clash-mode',
      'tv-setting-view-log',
      'tv-setting-log',
      'tv-setting-ports',
      'tv-setting-version-singbox',
      'tv-setting-version-app',
      'tv-setting-insecure',
    ]) {
      expect(find.byKey(ValueKey(key), skipOffstage: false), findsOneWidget, reason: key);
    }
    expect(find.text(S.of(context).splitTunneling), findsNothing);
    expect(find.text(S.of(context).globalSettings), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('tv-setting-version-singbox')), 200);
    expect(find.text('1.14.1'), findsOneWidget);
  });

  testWidgets('画出来的字都不小于电视上最小的字号', (tester) async {
    await pumpSettings(tester);
    expectTvFontSizes(tester);
  });

  testWidgets('值少的选项在行内：现在用的那个是深蓝底，打开时焦点在主题这一行现在用的那个上', (tester) async {
    await pumpSettings(tester);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));

    expect(tester.widget<TvCard>(chip('tv-setting-theme', l10n.systemDefault)).selected, isTrue);
    expect(tester.widget<TvCard>(chip('tv-setting-theme', l10n.themeDark)).selected, isFalse);
    expect(chipNode(tester, 'tv-setting-theme', l10n.systemDefault).hasFocus, isTrue);
  });

  testWidgets('换主题：右键挪到「深色」按确认键就换了，不弹对话框；焦点留在「深色」上', (tester) async {
    await pumpSettings(tester);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    final settings = tester.element(find.byType(SettingsPage)).read<SettingsCubit>().state;
    expect(settings.themeMode, ThemeMode.dark);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.widget<TvCard>(chip('tv-setting-theme', l10n.themeDark)).selected, isTrue);
    expect(chipNode(tester, 'tv-setting-theme', l10n.themeDark).hasFocus, isTrue);
  });

  testWidgets('从主题按下键进语言这一行：落在现在用的那个（跟随系统）上', (tester) async {
    await pumpSettings(tester);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(chipNode(tester, 'tv-setting-locale', l10n.systemDefault).hasFocus, isTrue);
  });

  testWidgets('节点排序在行内选，写入存储', (tester) async {
    await pumpSettings(tester);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    await pick(tester, 'tv-setting-sort', l10n.sortByDelay);
    expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.delay);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('日志等级在行内选，写入存储（没有订阅不触发重载）', (tester) async {
    await pumpSettings(tester);
    expect(SettingsStorage().logLevel, isNull);
    // LogLevel.name 为大写缩写（如 INFO），与 mobile 版下拉显示一致
    await pick(tester, 'tv-setting-log', 'INFO');
    expect(SettingsStorage().logLevel, LogLevel.info);
  });

  testWidgets('激活允许不安全连接开关：写入存储并同步网络层', (tester) async {
    await pumpSettings(tester);
    expect(SettingsStorage().allowInsecureConnections, isFalse);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('tv-setting-insecure')), 200);
    await tester.tap(find.byKey(const ValueKey('tv-setting-insecure')));
    await tester.pumpAndSettle();

    expect(SettingsStorage().allowInsecureConnections, isTrue);
    expect(DioClient().allowBadCertificates, isTrue);
  });

  testWidgets('内核没运行时出站模式只是一行读数（不带底色、不在拼块里）；端口排在最后一个能按的项前面', (tester) async {
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));

    final mode = find.byKey(const ValueKey('tv-setting-clash-mode'), skipOffstage: false);
    expect(tester.widget(mode), isA<TvInfoRow>());
    expect(find.descendant(of: mode, matching: find.text('Outbound mode', skipOffstage: false)), findsOneWidget);
    expect(find.text(S.of(context).serviceNotRunning, skipOffstage: false), findsOneWidget);
    // 端口显示存储配置值（MemoryStorage 未写入 → 默认 8890，同 mobile 数据源）
    expect(find.text('8890', skipOffstage: false), findsOneWidget);
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key), skipOffstage: false)).dy;
    expect(top('tv-setting-ports'), lessThan(top('tv-setting-insecure')));
    expect(top('tv-setting-version-app'), lessThan(top('tv-setting-insecure')));
  });

  testWidgets('内核运行时出站模式在行内切换，下发 setClashMode；行名是「出站模式」', (tester) async {
    final recordingBloc = _RecordingVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'global', 'direct'], currentMode: 'Rule')),
    );
    addTearDown(recordingBloc.close);
    await pumpSettings(tester, vpnBloc: recordingBloc);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));

    final row = find.byKey(const ValueKey('tv-setting-clash-mode'), skipOffstage: false);
    expect(find.descendant(of: row, matching: find.text('Outbound mode', skipOffstage: false)), findsOneWidget);
    expect(tester.widget<TvCard>(chip('tv-setting-clash-mode', l10n.rule)).selected, isTrue);
    await pick(tester, 'tv-setting-clash-mode', l10n.global);

    final changed = recordingBloc.events.whereType<VpnClashModeChanged>();
    expect(changed.single.mode, 'global');
  });

  testWidgets('焦点在出站模式上时内核停了：这一行变成读数，焦点不丢', (tester) async {
    final bloc = _SwitchableVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'global'], currentMode: 'Rule')),
    );
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    chipNode(tester, 'tv-setting-clash-mode', l10n.rule).requestFocus();
    await tester.pumpAndSettle();

    bloc.set(const VpnState());
    await tester.pumpAndSettle();
    expect(tester.widget(find.byKey(const ValueKey('tv-setting-clash-mode'), skipOffstage: false)), isA<TvInfoRow>());
    final primary = FocusManager.instance.primaryFocus;
    expect(primary, isNotNull);
    expect(primary, isNot(isA<FocusScopeNode>()), reason: '焦点要落在某一项上，不能只剩在页面上');
  });

  testWidgets('「代理日志」一行末尾不画「›」（电视上它像「按右键」，按右键却不动）', (tester) async {
    await pumpSettings(tester);
    final row = find.byKey(const ValueKey('tv-setting-view-log'), skipOffstage: false);
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.byType(Icon, skipOffstage: false)), findsNothing);
  });

  testWidgets('只有一行字的开关行（代理日志）和行内选值的行一样高，同一页的行高不参差', (tester) async {
    await pumpSettings(tester);
    double height(String key) => tester.getSize(find.byKey(ValueKey(key), skipOffstage: false)).height;
    final optionRow = height('tv-setting-theme');
    expect(height('tv-setting-log'), optionRow);
    expect(height('tv-setting-view-log'), optionRow);
  });

  testWidgets('拼块：外观与语言一组，节点两项一组，日志两项一组；允许不安全连接单独一块', (tester) async {
    final bloc = _RecordingVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'global'], currentMode: 'Rule')),
    );
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);

    BorderRadius? radiusOf(String key) {
      final widget = tester.widget(find.byKey(ValueKey(key), skipOffstage: false));
      if (widget is TvOptionRow) return widget.radius;
      return tester
          .widget<TvSurface>(find.descendant(of: find.byKey(ValueKey(key), skipOffstage: false), matching: find.byType(TvSurface), skipOffstage: false).first)
          .radius;
    }

    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);
    const top = BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small);
    const bottom = BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big);
    expect(radiusOf('tv-setting-theme'), top);
    expect(radiusOf('tv-setting-locale'), bottom);
    expect(radiusOf('tv-setting-sort'), top);
    expect(radiusOf('tv-setting-clash-mode'), bottom);
    expect(radiusOf('tv-setting-view-log'), top);
    expect(radiusOf('tv-setting-log'), bottom);
    // 列表按需构建：最后一项滚到附近才有
    await tester.scrollUntilVisible(find.byKey(const ValueKey('tv-setting-insecure')), 200);
    expect(radiusOf('tv-setting-insecure'), const BorderRadius.all(big));
    // 和手机一样归在「进阶配置」组名下
    final header = find.text(S.of(tester.element(find.byType(SettingsPage))).advancedConfiguration);
    expect(header, findsOneWidget);
    expect(tester.getTopLeft(header).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('tv-setting-insecure'))).dy));
  });

  testWidgets('行变矮：同屏放得下的设置项比原来多（主题、语言、排序、出站模式都在第一屏）', (tester) async {
    final bloc = _RecordingVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'global'], currentMode: 'Rule')),
    );
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);
    for (final key in ['tv-setting-theme', 'tv-setting-locale', 'tv-setting-sort', 'tv-setting-clash-mode']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: '$key 应在第一屏');
    }
  });

  testWidgets('日志等级：在现在用的那个上按确认键等于不改，不重新载入配置；换了才载入', (tester) async {
    late _SpyProfileCubit spy;
    await pumpSettings(tester, makeProfileCubit: (b) => spy = _SpyProfileCubit(b));
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    await pick(tester, 'tv-setting-log', l10n.defaultValue);
    expect(spy.selected, isEmpty);
    await pick(tester, 'tv-setting-log', 'INFO');
    expect(spy.selected, [1]);
  });

  testWidgets('出站模式：内核给的当前模式和列表大小写不同（rule / Rule）时也认得出现在用的那个', (tester) async {
    final bloc = _RecordingVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'Global', 'Direct'], currentMode: 'rule')),
    );
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    expect(tester.widget<TvCard>(chip('tv-setting-clash-mode', l10n.rule)).selected, isTrue);
    await pick(tester, 'tv-setting-clash-mode', l10n.rule);
    expect(bloc.events.whereType<VpnClashModeChanged>(), isEmpty, reason: '现在用的模式不重复下发');
    await pick(tester, 'tv-setting-clash-mode', l10n.global);
    expect(bloc.events.whereType<VpnClashModeChanged>().single.mode, 'Global');
  });

  testWidgets('出站模式：内核在运行、只是没给模式列表时不显示这一项（同手机），不写「服务未运行」', (tester) async {
    final bloc = _RecordingVpnBloc(VpnState(clashMode: ClientClashMode(modes: const [], currentMode: '')));
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    expect(find.byKey(const ValueKey('tv-setting-clash-mode'), skipOffstage: false), findsNothing);
    expect(find.text(l10n.serviceNotRunning, skipOffstage: false), findsNothing);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('960x540、$scale 倍字号：一路按下键到最后一项，列表滚到底，下面留出安全区', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpSettings(tester, size: const Size(960, 540));
      final insecure = find.byKey(const ValueKey('tv-setting-insecure'), skipOffstage: false);
      final surface = find.descendant(of: insecure, matching: find.byType(TvSurface), skipOffstage: false);
      for (var i = 0; i < 12 && !Focus.of(tester.element(surface)).hasPrimaryFocus; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(Focus.of(tester.element(surface)).hasPrimaryFocus, isTrue);
      expectListEnd(tester, insecure);
    });
  }

  testWidgets('最后一项拿着焦点时变高、变矮（开关的说明长短不同）：列表仍然滚到底', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SettingsStorage().allowInsecureConnections = true;
    addTearDown(() => SettingsStorage().allowInsecureConnections = false);
    await pumpSettings(tester, size: const Size(960, 540));
    final insecure = find.byKey(const ValueKey('tv-setting-insecure'), skipOffstage: false);
    final surface = find.descendant(of: insecure, matching: find.byType(TvSurface), skipOffstage: false);
    for (var i = 0; i < 12 && !Focus.of(tester.element(surface)).hasPrimaryFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expectListEnd(tester, insecure);
    final before = tester.getSize(surface).height;

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(SettingsStorage().allowInsecureConnections, isFalse);
    expect(tester.getSize(surface).height, greaterThan(before), reason: '这一行没有变高，测不出');
    expectListEnd(tester, insecure);

    // 再打开、再关掉：先变矮再变高，也一样
    for (final on in [true, false]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(SettingsStorage().allowInsecureConnections, on);
      expectListEnd(tester, insecure);
    }
  });

  testWidgets('960x540：从最后一项一路按上键回到第一行，组名也露出来', (tester) async {
    await pumpSettings(tester, size: const Size(960, 540));
    final theme = find.byKey(const ValueKey('tv-setting-theme'), skipOffstage: false);
    final position = Scrollable.of(tester.element(theme)).position;
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(position.pixels, greaterThan(0), reason: '列表一屏就放得下，测不出滚动');
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    final onFirstRow = FocusManager.instance.primaryFocus!.context!
        .findAncestorWidgetOfExactType<TvOptionRow<ThemeMode>>();
    expect(onFirstRow?.key, const ValueKey('tv-setting-theme'), reason: '焦点应该在第一行');
    expect(position.pixels, 0, reason: '第一行上面的组名没有露出来');
  });

  testWidgets('960x540、1.3 倍字号、内核没运行：一路按下键能走到最后的「允许不安全连接」', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSettings(tester, size: const Size(960, 540));
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final insecure = find.byKey(const ValueKey('tv-setting-insecure'), skipOffstage: false);
    expect(insecure, findsOneWidget, reason: '最后一项要已经建好');
    final node = Focus.of(tester.element(find.descendant(of: insecure, matching: find.byType(TvSurface), skipOffstage: false)));
    expect(node.hasPrimaryFocus, isTrue);
  });

  testWidgets('组名和下面拼块里的字左对齐', (tester) async {
    await pumpSettings(tester);
    final l10n = S.of(tester.element(find.byType(SettingsPage)));
    expect(tester.getRect(find.text(l10n.appearanceAndLanguage)).left, tester.getRect(find.text(l10n.appTheme)).left);
  });
}

// 页面级依赖由 BlocProvider / get_it 提供，不再需要 StateWrapperVM 替身。

/// 固定状态、记录命令事件的 VpnBloc 替身（避免真实 method channel 调用）
class _RecordingVpnBloc extends VpnBloc {
  _RecordingVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;
  final List<VpnEvent> events = [];

  @override
  VpnState get state => _state;

  @override
  void add(VpnEvent event) => events.add(event);
}

/// 状态可以换的 VpnBloc 替身：模拟内核在页面打开期间停下
class _SwitchableVpnBloc extends VpnBloc {
  _SwitchableVpnBloc(this._current) : super(singBox: NoopFlutterSingBox());

  VpnState _current;

  @override
  VpnState get state => _current;

  void set(VpnState next) {
    _current = next;
    emit(next);
  }
}

/// 记下 select 的调用（重新载入配置的入口），不真的去读订阅库
class _SpyProfileCubit extends ProfileCubit {
  _SpyProfileCubit(VpnBloc bloc) : super(vpnBloc: bloc, initialProfileId: 1);

  final selected = <int>[];

  @override
  Future<void> select(int profileId) async => selected.add(profileId);
}

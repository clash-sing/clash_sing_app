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
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// SettingsPage 的 TV 分支测试：
/// 1. TV 形态的设置页只有主题、语言、进阶配置入口和版本，不含分应用代理/全局设置入口；
/// 2. 不常改的设置都在进阶配置页（从入口推入，按返回键回到设置页、焦点回到入口）；
/// 3. 允许不安全连接开关：激活即写入 SettingsStorage 并同步 DioClient；
/// 4. 日志级别、节点排序弹窗选择：写入 SettingsStorage（无订阅不触发重载）；
/// 5. Clash 模式与端口显示条目存在性/切换下发；
/// 6. 选项弹窗打开时焦点落在现在用的那一项上。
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
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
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
    final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: 0);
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

  /// 打开进阶配置页
  Future<void> openAdvanced(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('tv-setting-advanced')));
    await tester.pumpAndSettle();
  }

  FocusNode nodeOf(WidgetTester tester, Finder finder) =>
      Focus.of(tester.element(find.descendant(of: finder, matching: find.byType(TvSurface)).first));

  testWidgets('渲染精简设置项且不含分应用代理/全局设置入口', (tester) async {
    await pumpSettings(tester);

    final context = tester.element(find.byType(SettingsPage));
    expect(find.byKey(const ValueKey('tv-setting-theme')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-setting-locale')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-setting-advanced')), findsOneWidget);
    // 不常改的设置不在第一层
    for (final key in ['tv-setting-insecure', 'tv-setting-clash-mode', 'tv-setting-log', 'tv-setting-view-log']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: '$key 应在进阶配置里');
    }
    // 排除项负断言：分应用代理/全局设置不进 TV 设置页
    expect(find.text(S.of(context).splitTunneling), findsNothing);
    expect(find.text(S.of(context).globalSettings), findsNothing);

    // 版本组在列表底部，滚动后可见且展示 mock 的 sing-box 版本号
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('tv-setting-version-singbox')),
      200,
    );
    expect(find.text('1.14.1'), findsOneWidget);
  });

  testWidgets('进阶配置：不常改的设置都在这里，打开时焦点在第一项（节点排序），按返回键回到入口', (tester) async {
    await pumpSettings(tester);
    await openAdvanced(tester);

    for (final key in [
      'tv-setting-sort',
      'tv-setting-clash-mode',
      'tv-setting-view-log',
      'tv-setting-log',
      'tv-setting-insecure',
      'tv-setting-ports',
    ]) {
      await tester.scrollUntilVisible(find.byKey(ValueKey(key)), 200);
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    await tester.scrollUntilVisible(find.byKey(const ValueKey('tv-setting-sort')), -200);
    // 打开时焦点不落在会改变安全性的开关上：落在第一项，这个开关排在最后
    expect(nodeOf(tester, find.byKey(const ValueKey('tv-setting-sort'))).hasFocus, isTrue);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('tv-setting-insecure'), skipOffstage: false)).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('tv-setting-log'), skipOffstage: false)).dy),
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tv-setting-sort')), findsNothing);
    expect(nodeOf(tester, find.byKey(const ValueKey('tv-setting-advanced'))).hasFocus, isTrue);
  });

  testWidgets('设置项拼成拼块：主题和语言一组，进阶配置单独一块；进阶配置页里日志两项一组', (tester) async {
    await pumpSettings(tester);

    BorderRadius? radiusOf(String key) => tester
        .widget<TvSurface>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)))
        .radius;
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);
    const top = BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small);
    const bottom = BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big);

    expect(radiusOf('tv-setting-theme'), top);
    expect(radiusOf('tv-setting-locale'), bottom);
    expect(rect('tv-setting-locale').top - rect('tv-setting-theme').bottom, Tiles.gap);
    expect(radiusOf('tv-setting-advanced'), const BorderRadius.all(big));

    await openAdvanced(tester);
    expect(radiusOf('tv-setting-view-log'), top);
    expect(radiusOf('tv-setting-log'), bottom);
    expect(radiusOf('tv-setting-insecure'), const BorderRadius.all(big));
  });

  testWidgets('选项弹窗打开时焦点落在现在用的那一项上', (tester) async {
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));

    await tester.tap(find.byKey(const ValueKey('tv-setting-theme')));
    await tester.pumpAndSettle();

    // 主题默认跟随系统
    final current = find.ancestor(
      of: find.text(S.of(context).systemDefault).last,
      matching: find.byType(TvListItem),
    );
    expect(nodeOf(tester, current).hasFocus, isTrue);
  });

  testWidgets('选项弹窗里的选项拼成一组拼块', (tester) async {
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));
    await tester.tap(find.byKey(const ValueKey('tv-setting-theme')));
    await tester.pumpAndSettle();

    BorderRadius? radiusOf(String text) => tester
        .widget<TvSurface>(find.descendant(
          of: find.ancestor(of: find.text(text).last, matching: find.byType(TvListItem)),
          matching: find.byType(TvSurface),
        ))
        .radius;
    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);
    // 跟随系统、浅色、深色
    expect(radiusOf(S.of(context).systemDefault), const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(radiusOf(S.of(context).themeLight), const BorderRadius.all(small));
    expect(radiusOf(S.of(context).themeDark), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
  });

  testWidgets('节点排序弹窗选择写入存储', (tester) async {
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));
    await openAdvanced(tester);

    await tester.scrollUntilVisible(find.byKey(const ValueKey('tv-setting-sort')), 200);
    await tester.tap(find.byKey(const ValueKey('tv-setting-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.of(context).sortByDelay));
    await tester.pumpAndSettle();

    expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.delay);
  });

  testWidgets('激活允许不安全连接开关:写入存储并同步网络层', (tester) async {
    await pumpSettings(tester);
    await openAdvanced(tester);
    expect(SettingsStorage().allowInsecureConnections, isFalse);

    await tester.tap(find.byKey(const ValueKey('tv-setting-insecure')));
    await tester.pumpAndSettle();

    expect(SettingsStorage().allowInsecureConnections, isTrue);
    expect(DioClient().allowBadCertificates, isTrue);
  });

  testWidgets('日志级别弹窗选择写入存储(无订阅不触发重载)', (tester) async {
    await pumpSettings(tester);
    await openAdvanced(tester);
    expect(SettingsStorage().logLevel, isNull);

    // 进阶配置页有 Clash 模式/端口条目，日志条目落到首屏外,先滚动到位
    // (列表 children 为固定列表、全部即建,scrollUntilVisible 不会触发拖拽;
    // ensureVisible 的滚动动画由后续 pump 驱动,不可 await 其 future——
    // FakeAsync 下不 pump 它永远不完成,await 会死锁)
    Scrollable.ensureVisible(
      tester.element(find.byKey(const ValueKey('tv-setting-log'))),
      duration: const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tv-setting-log')));
    await tester.pumpAndSettle();
    // LogLevel.name 为大写缩写（如 INFO），与 mobile 版下拉显示一致
    await tester.tap(find.text('INFO'));
    await tester.pumpAndSettle();

    expect(SettingsStorage().logLevel, LogLevel.info);
  });

  testWidgets('渲染 Clash 模式与端口显示条目(内核未运行不可切换)', (tester) async {
    // 内核未运行时 VpnBloc.state.clashMode 为 null
    await pumpSettings(tester);
    final context = tester.element(find.byType(SettingsPage));
    await openAdvanced(tester);

    expect(find.byKey(const ValueKey('tv-setting-clash-mode')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-setting-ports')), findsOneWidget);

    // 未运行:Clash 模式副标题提示服务未运行
    expect(find.text(S.of(context).serviceNotRunning), findsOneWidget);
    // 端口显示存储配置值(MemoryStorage 未写入 → 默认 8890,同 mobile 数据源)
    expect(find.text('8890'), findsOneWidget);
  });

  testWidgets('内核没运行时 Clash 模式只是一行读数（不带底色、不在拼块里）；端口排在最后一个能按的项前面，滚得到', (tester) async {
    await pumpSettings(tester);
    await openAdvanced(tester);

    final mode = find.byKey(const ValueKey('tv-setting-clash-mode'));
    expect(tester.widget(mode), isA<TvInfoRow>());
    // 排序那一组只剩它自己：整块大圆角
    expect(
      tester.widget<TvSurface>(find.descendant(of: find.byKey(const ValueKey('tv-setting-sort')), matching: find.byType(TvSurface))).radius,
      const BorderRadius.all(Radius.circular(Tiles.outer)),
    );
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key), skipOffstage: false)).dy;
    expect(top('tv-setting-ports'), lessThan(top('tv-setting-insecure')));
  });

  testWidgets('焦点在 Clash 模式上时内核停了：这一项变成读数，焦点回到上一个拿过焦点的项（打开时的「排序」），不丢', (tester) async {
    final bloc = _SwitchableVpnBloc(
      VpnState(clashMode: ClientClashMode(modes: const ['Rule', 'global'], currentMode: 'Rule')),
    );
    addTearDown(bloc.close);
    await pumpSettings(tester, vpnBloc: bloc);
    await openAdvanced(tester);
    nodeOf(tester, find.byKey(const ValueKey('tv-setting-clash-mode'))).requestFocus();
    await tester.pump();

    bloc.set(const VpnState());
    await tester.pumpAndSettle();
    expect(tester.widget(find.byKey(const ValueKey('tv-setting-clash-mode'))), isA<TvInfoRow>());
    expect(nodeOf(tester, find.byKey(const ValueKey('tv-setting-sort'))).hasFocus, isTrue);
  });

  testWidgets('内核运行时 Clash 模式弹窗选择下发 setClashMode', (tester) async {
    final recordingBloc = _RecordingVpnBloc(
      VpnState(
        clashMode: ClientClashMode(
          modes: const ['Rule', 'global', 'direct'],
          currentMode: 'Rule',
        ),
      ),
    );
    addTearDown(recordingBloc.close);
    await pumpSettings(tester, vpnBloc: recordingBloc);

    final context = tester.element(find.byType(SettingsPage));
    await openAdvanced(tester);
    // 运行中:副标题为当前模式名(rule → 「规则」)
    expect(find.text(S.of(context).rule), findsWidgets);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('tv-setting-clash-mode')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('tv-setting-clash-mode')));
    await tester.pumpAndSettle();
    // 弹窗按内核返回的模式列表展示(此处三项)
    await tester.tap(find.text(S.of(context).global));
    await tester.pumpAndSettle();

    final changed = recordingBloc.events.whereType<VpnClashModeChanged>();
    expect(changed.single.mode, 'global');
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

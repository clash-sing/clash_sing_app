import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// SettingsPage 的 TV 分支测试：
/// 1. TV 形态渲染精简设置项（主题/日志等），且不含分应用代理/全局设置入口；
/// 2. 允许不安全连接开关：激活即写入 SettingsStorage 并同步 DioClient；
/// 3. 日志级别弹窗选择：写入 SettingsStorage（无订阅不触发重载）；
/// 4. Clash 模式与端口显示条目存在性/切换下发（终审补实现项）。
void main() {
  // 注入 MemoryStorage,隔离 MMKV(页面读写设置项;端口显示读 cs_settings)
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  /// 强制 isTv=true 渲染 TV 形态(视口取 TV 尺度 1280x720)
  Future<void> pumpSettings(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    // theme/locale 的真实 notifier 会写 MMKV,override 为只读初值(测试只渲染不触发写入)
    final container = ProviderContainer(overrides: [
      isTvProvider.overrideWith((ref) => true),
      themeProvider.overrideWithValue(ThemeMode.system),
      localeProvider.overrideWithValue(null),
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM()),
      ...overrides,
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const SettingsPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('渲染精简设置项且不含分应用代理/全局设置入口', (tester) async {
    await pumpSettings(tester);

    final context = tester.element(find.byType(SettingsPage));
    expect(find.byKey(const ValueKey('tv-setting-theme')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-setting-log')), findsOneWidget);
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

  testWidgets('激活允许不安全连接开关:写入存储并同步网络层', (tester) async {
    await pumpSettings(tester);
    expect(SettingsStorage().allowInsecureConnections, isFalse);

    await tester.tap(find.byKey(const ValueKey('tv-setting-insecure')));
    await tester.pumpAndSettle();

    expect(SettingsStorage().allowInsecureConnections, isTrue);
    expect(DioClient().allowBadCertificates, isTrue);
  });

  testWidgets('日志级别弹窗选择写入存储(无订阅不触发重载)', (tester) async {
    await pumpSettings(tester);
    expect(SettingsStorage().logLevel, isNull);

    // 高级组新增 Clash 模式/端口条目后日志条目落到首屏外,先滚动到位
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
    // clashMode stream 无数据(内核未运行,与 mobile 版可用性条件一致)
    await pumpSettings(tester, overrides: [
      clashModeStreamProvider.overrideWith((ref) => const Stream.empty()),
    ]);

    expect(find.byKey(const ValueKey('tv-setting-clash-mode')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-setting-ports')), findsOneWidget);

    final context = tester.element(find.byType(SettingsPage));
    // 未运行:Clash 模式副标题提示服务未运行
    expect(find.text(S.of(context).serviceNotRunning), findsOneWidget);
    // 端口显示存储配置值(MemoryStorage 未写入 → 默认 8890,同 mobile 数据源)
    expect(find.text('8890'), findsOneWidget);
  });

  testWidgets('内核运行时 Clash 模式弹窗选择下发 setClashMode', (tester) async {
    final fakeSingBox = _FakeFlutterSingBox();
    await pumpSettings(tester, overrides: [
      flutterSingBoxProvider.overrideWithValue(fakeSingBox),
      clashModeStreamProvider.overrideWith(
        (ref) => Stream.value(
          ClientClashMode(modes: ['Rule', 'global', 'direct'], currentMode: 'Rule'),
        ),
      ),
    ]);

    final context = tester.element(find.byType(SettingsPage));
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

    expect(fakeSingBox.setModes, contains('global'));
  });
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖,状态完全由测试控制;
/// profileId=0 → hasProfile=false,日志级别写入后不触发订阅重载路径
class _FakeStateWrapperVM extends StateWrapperVM {
  @override
  StateWrapper build() => StateWrapper(state: const ProxyStopped(), profileId: 0);
}

/// 记录 setClashMode 下发的假内核实例(避免真实 method channel 调用)
class _FakeFlutterSingBox extends FlutterSingBox {
  final List<String> setModes = [];

  @override
  Future<void> setClashMode(String clashMode) async {
    setModes.add(clashMode);
  }
}

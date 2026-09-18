import 'package:clash_sing_app/generated/app_localizations.dart';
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

/// SettingsPage 的 TV 分支测试：
/// 1. TV 形态渲染精简设置项（主题/日志等），且不含分应用代理/全局设置入口；
/// 2. 允许不安全连接开关：激活即写入 SettingsStorage 并同步 DioClient；
/// 3. 日志级别弹窗选择：写入 SettingsStorage（无订阅不触发重载）。
void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV(页面读写设置项)

  /// 强制 isTv=true 渲染 TV 形态(视口取 TV 尺度 1280x720)
  Future<void> pumpSettings(WidgetTester tester) async {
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

    await tester.tap(find.byKey(const ValueKey('tv-setting-log')));
    await tester.pumpAndSettle();
    // LogLevel.name 为大写缩写（如 INFO），与 mobile 版下拉显示一致
    await tester.tap(find.text('INFO'));
    await tester.pumpAndSettle();

    expect(SettingsStorage().logLevel, LogLevel.info);
  });
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖,状态完全由测试控制;
/// profileId=0 → hasProfile=false,日志级别写入后不触发订阅重载路径
class _FakeStateWrapperVM extends StateWrapperVM {
  @override
  StateWrapper build() => StateWrapper(state: const ProxyStopped(), profileId: 0);
}

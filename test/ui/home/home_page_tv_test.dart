import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// HomePage 的 TV 分支测试：
/// 1. 未启动状态显示「点击连接」大开关；
/// 2. 运行中状态显示「已连接」且开关仍在（可停止）。
///
/// subscriptionItemVMProvider 刻意不 override——测试环境无 MMKV，provider
/// 会 AsyncError，这正是要验证的容忍路径（订阅摘要渲染占位而非抛错）。
void main() {
  /// 强制 isTv=true 渲染 TV 形态（视口取 TV 尺度 1280x720）
  Future<void> pumpHome(WidgetTester tester, StateWrapper state) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(overrides: [
      isTvProvider.overrideWith((ref) => true),
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM(state)),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const HomePage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('未启动状态显示「点击连接」大开关', (tester) async {
    await pumpHome(tester, StateWrapper(state: const ProxyStopped(), profileId: 1));

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    // 测试环境默认英文 locale，文案断言与 en arb 一致
    expect(find.text('Tap to Connect'), findsOneWidget);
    // 订阅摘要容忍 provider AsyncError：渲染占位而非抛错（容忍路径真实执行）
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('运行中状态显示「已连接」且开关可停止', (tester) async {
    await pumpHome(tester, StateWrapper(state: const ProxyStarted(), profileId: 1));

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖，状态完全由测试控制
class _FakeStateWrapperVM extends StateWrapperVM {
  _FakeStateWrapperVM(this.initial);

  final StateWrapper initial;

  @override
  StateWrapper build() => initial;
}

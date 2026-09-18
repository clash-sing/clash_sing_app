import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// SubsPage 的 TV 分支测试：
/// 1. 空订阅列表末尾固定渲染 Web 导入入口（`tv-web-import-entry`）；
/// 2. 有订阅时渲染订阅卡片（`tv-sub-card-N`），
///    且当前订阅叠加选中标记（`tv-sub-card-current-N`）。
///
/// subscriptionItemVMProvider 刻意不 override——测试环境无 MMKV，provider
/// 会 AsyncError，这正是要验证的容忍路径（卡片渲染占位而非抛错）。
void main() {
  /// 强制 isTv=true 渲染 TV 形态（视口取 TV 尺度 1280x720）
  Future<void> pumpSubs(
    WidgetTester tester, {
    required List<int> ids,
    int currentProfileId = 0,
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(overrides: [
      isTvProvider.overrideWith((ref) => true),
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM(currentProfileId)),
      subsVMProvider.overrideWith(() => _FakeSubsVM(ids)),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const SubsPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('空订阅时显示 Web 导入入口卡片', (tester) async {
    await pumpSubs(tester, ids: []);

    expect(find.byKey(const ValueKey('tv-web-import-entry')), findsOneWidget);
  });

  testWidgets('有订阅时渲染订阅卡片且当前订阅有标记', (tester) async {
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);

    expect(find.byKey(const ValueKey('tv-sub-card-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-sub-card-current-1')), findsOneWidget);
  });
}

/// 手工构造 profileIds，绕过真实 build 中的 ProfileStorage 依赖
class _FakeSubsVM extends SubsVM {
  _FakeSubsVM(this.ids);

  final List<int> ids;

  @override
  SubsState build() => SubsState(profileIds: ids);
}

/// 绕过真实 build 中的 MMKV / 内核 stream 依赖，状态完全由测试控制
class _FakeStateWrapperVM extends StateWrapperVM {
  _FakeStateWrapperVM(this.profileId);

  final int profileId;

  @override
  StateWrapper build() => StateWrapper(state: const ProxyStopped(), profileId: profileId);
}

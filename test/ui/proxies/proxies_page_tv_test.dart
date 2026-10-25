import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/proxies/vm/proxies_page_vm.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// ProxiesPage 的 TV 分支测试：壳接入 tvUI 后，TV 形态渲染
/// 左组列表（`tv-group-item-N`）与首个分组的节点网格（`tv-proxy-card-<tag>`）。
void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV(页面读排序/视图设置)

  testWidgets('渲染组列表与首个分组的节点', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    addTearDown(profileCubit.close);

    final container = ProviderContainer(overrides: [
      proxiesPageViewModelProvider.overrideWith(() => _FakeProxiesVM()),
      groupVMProvider.overrideWith(() => _FakeGroupVM()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
        ],
        child: MaterialApp(
          home: const ProxiesPage(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('tv-group-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsOneWidget);
  });
}

// 页面级依赖由 BlocProvider 提供，不再需要 StateWrapperVM 替身。

/// 手工构造一个 selector 分组(tag: '-selector', selected: '节点A')与两个节点;
/// 不 watch 任何 provider,排序/测速等交互走真 notifier 时再单独覆盖
class _FakeProxiesVM extends ProxiesPageViewModel {
  @override
  ProxiesPageState build() {
    final items = [
      ClientGroupItem(tag: '节点A', type: OutboundType.selector, urlTestTime: 1000, urlTestDelay: 120),
      ClientGroupItem(tag: '节点B', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0),
    ];
    return ProxiesPageState(
      singBox: null,
      groups: [
        ClientGroup(
          tag: '-selector',
          type: OutboundType.selector,
          selectable: true,
          selected: '节点A',
          isExpand: false,
          items: items,
        ),
      ],
      groupItems: items.toSet(),
    );
  }
}

/// 返回空组状态(fake ProxiesVM 不 watch 它,占位以隔离真实依赖)
class _FakeGroupVM extends GroupVM {
  @override
  GroupState build() => GroupState();
}

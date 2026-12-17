import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// SubsPage 的 TV 分支测试：
/// 1. 空订阅列表末尾固定渲染 Web 导入入口（`tv-web-import-entry`）；
/// 2. 有订阅时渲染订阅卡片（`tv-sub-card-N`），
///    且当前订阅叠加选中标记（`tv-sub-card-current-N`）；
/// 3. 打开时焦点落在当前订阅上；菜单打开时焦点落在最常用的那一项上：
///    当前订阅是「更新」（它已经是当前的，不再列「设为当前」），别的订阅是「设为当前」。
///
/// 订阅卡片数据经 SubscriptionItemCubit 懒加载：假 ids 不在库中时落错误
/// 条目，卡片渲染占位（容忍路径，与旧 MMKV 时代的 AsyncError 等价）。
/// SubsCubit 构造经 sl 读仓库 → 各用例先经 runAsync 构建内存库注册
/// （append_rules_page_test 的 testWidgets×drift 先例同款）。
void main() {
  // 本文件各用例构建的内存库（tearDown 逐个关闭，避免 drift 并存告警）
  final openedDbs = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 构建内存库并注册仓库（须在真实事件循环内调用）。
  Future<void> bootstrapDb(WidgetTester tester) async {
    await tester.runAsync(() async {
      final db = AppDatabase(NativeDatabase.memory());
      final profiles = ProfileRepository(db: db);
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      openedDbs.add(db);
    });
  }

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
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(
      vpnBloc: vpnBloc,
      initialProfileId: currentProfileId,
    );
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);

    final subsCubit = _FakeSubsCubit(ids);
    addTearDown(subsCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: vpnBloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
            BlocProvider<SubscriptionItemCubit>.value(
              value: subscriptionItemCubit,
            ),
            BlocProvider<SubsCubit>.value(value: subsCubit),
          ],
          child: MaterialApp(
            // 和 App 里一样放在焦点管理下，才看得出默认焦点落在哪里
            home: const TvFocusScope(child: SubsPage()),
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('空订阅时显示 Web 导入入口卡片', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: []);

    expect(find.byKey(const ValueKey('tv-web-import-entry')), findsOneWidget);
  });

  testWidgets('有订阅时渲染订阅卡片且当前订阅有标记', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);

    expect(find.byKey(const ValueKey('tv-sub-card-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-sub-card-current-1')), findsOneWidget);
  });

  FocusNode nodeOf(WidgetTester tester, Finder finder) =>
      Focus.of(tester.element(find.descendant(of: finder, matching: find.byType(TvSurface)).first));

  testWidgets('打开时焦点落在当前订阅上', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    expect(nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-2'))).hasFocus, isTrue);
  });

  testWidgets('当前订阅的菜单：焦点在「更新」上，没有「设为当前」', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final context = tester.element(find.byType(SubsPage));

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.text(S.of(context).setAsCurrent), findsNothing);
    expect(nodeOf(tester, find.ancestor(of: find.text(S.of(context).syncSubscription), matching: find.byType(TvListItem))).hasFocus, isTrue);
  });

  testWidgets('别的订阅的菜单：焦点在「设为当前」上', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final context = tester.element(find.byType(SubsPage));

    nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-1'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(nodeOf(tester, find.ancestor(of: find.text(S.of(context).setAsCurrent), matching: find.byType(TvListItem))).hasFocus, isTrue);
  });
}

/// 手工构造 profileIds，绕过真实 build 中的仓库依赖
/// （基类构造仍经 sl 读一次仓库，测试已注册内存库）
class _FakeSubsCubit extends SubsCubit {
  _FakeSubsCubit(this.ids);

  final List<int> ids;

  @override
  SubsState get state => SubsState(profileIds: ids);
}

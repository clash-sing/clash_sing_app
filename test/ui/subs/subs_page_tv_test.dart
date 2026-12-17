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
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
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

  late _FakeSubsCubit subs;
  late ProfileCubit profile;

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
    profile = profileCubit;
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);

    final subsCubit = _FakeSubsCubit(ids);
    subs = subsCubit;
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

    final entry = find.byKey(const ValueKey('tv-web-import-entry'));
    expect(entry, findsOneWidget);
    // 写要做的事和怎么做，不写「Web 导入」这种说法
    expect(find.descendant(of: entry, matching: find.text('Add subscription')), findsOneWidget);
    expect(find.descendant(of: entry, matching: find.text('Scan with your phone to add')), findsOneWidget);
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

  BorderRadius? radiusOf(WidgetTester tester, Finder finder) =>
      tester.widget<TvSurface>(find.descendant(of: finder, matching: find.byType(TvSurface)).first).radius;
  const big = Radius.circular(Tiles.outer);
  const small = Radius.circular(Tiles.inner);
  const top = BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small);
  const bottom = BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big);

  testWidgets('订阅拼成一组拼块，Web 导入单独一块', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);

    final a = find.byKey(const ValueKey('tv-sub-card-1'));
    final b = find.byKey(const ValueKey('tv-sub-card-2'));
    final web = find.byKey(const ValueKey('tv-web-import-entry'));
    expect(radiusOf(tester, a), top);
    expect(radiusOf(tester, b), bottom);
    expect(radiusOf(tester, web), const BorderRadius.all(big));
    expect(tester.getRect(b).top - tester.getRect(a).bottom, Tiles.gap);
    expect(tester.getRect(web).top - tester.getRect(b).bottom, TvStyle.gap);
  });

  testWidgets('订阅菜单：设为当前和更新一组，删除单独一组', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final context = tester.element(find.byType(SubsPage));
    nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-1'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    Finder item(String text) => find.ancestor(of: find.text(text), matching: find.byType(TvListItem));
    expect(radiusOf(tester, item(S.of(context).setAsCurrent)), top);
    expect(radiusOf(tester, item(S.of(context).syncSubscription)), bottom);
    expect(radiusOf(tester, item(S.of(context).deleteSubscription)), const BorderRadius.all(big));
  });

  testWidgets('删除要再确认一次：焦点先在「取消」上，取消不删，确认才删', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final context = tester.element(find.byType(SubsPage));
    final l10n = S.of(context);
    Finder item(String text) => find.ancestor(of: find.text(text), matching: find.byType(TvListItem));

    Future<void> openDelete() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      nodeOf(tester, item(l10n.deleteSubscription)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    await openDelete();
    expect(find.text(l10n.confirmDelete), findsOneWidget);
    expect(nodeOf(tester, item(l10n.cancel)).hasFocus, isTrue);
    // 和菜单一样，「删除」单独一块，不和「取消」拼在一起
    expect(radiusOf(tester, item(l10n.cancel)), const BorderRadius.all(big));
    expect(radiusOf(tester, item(l10n.delete)), const BorderRadius.all(big));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(subs.deleted, isEmpty);
    expect(find.text(l10n.confirmDelete), findsNothing);

    // 回到当前订阅上再来一次，这次选「删除」
    nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-2'))).requestFocus();
    await tester.pump();
    await openDelete();
    nodeOf(tester, item(l10n.delete)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(subs.deleted, [2]);
  });

  group('删掉拿着焦点的订阅：焦点交给下一个，没有下一个交给上一个，一个都不剩时交给「添加订阅」', () {
    Future<void> deleteFocused(WidgetTester tester) async {
      final l10n = S.of(tester.element(find.byType(SubsPage)));
      Finder item(String text) => find.ancestor(of: find.text(text), matching: find.byType(TvListItem));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      nodeOf(tester, item(l10n.deleteSubscription)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      nodeOf(tester, item(l10n.delete)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    bool cardFocused(WidgetTester tester, String key) => nodeOf(tester, find.byKey(ValueKey(key))).hasFocus;

    testWidgets('中间的', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 2);
      expect(cardFocused(tester, 'tv-sub-card-2'), isTrue);
      await deleteFocused(tester);
      expect(subs.deleted, [2]);
      expect(cardFocused(tester, 'tv-sub-card-3'), isTrue);
    });

    testWidgets('最后一个', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
      await deleteFocused(tester);
      expect(cardFocused(tester, 'tv-sub-card-1'), isTrue);
    });

    testWidgets('唯一的一个', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1], currentProfileId: 1);
      await deleteFocused(tester);
      expect(cardFocused(tester, 'tv-web-import-entry'), isTrue);
    });
  });

  testWidgets('订阅很多、当前的那个在一屏以外：打开时焦点仍落在它上面', (tester) async {
    await bootstrapDb(tester);
    final ids = [for (var i = 1; i <= 30; i++) i];
    await pumpSubs(tester, ids: ids, currentProfileId: 30);

    expect(nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-30'), skipOffstage: false)).hasFocus, isTrue);
  });

  testWidgets('别的订阅设为当前以后：焦点留在它上面，不丢', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-1'))).requestFocus();
    await tester.pump();

    // 设为当前：当前订阅换成 1（和 SubsCubit.select 之后 ProfileCubit 推出来的一样）
    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(nodeOf(tester, find.byKey(const ValueKey('tv-sub-card-1'))).hasFocus, isTrue);
  });
}

/// 手工构造 profileIds，绕过真实 build 中的仓库依赖
/// （基类构造仍经 sl 读一次仓库，测试已注册内存库）
class _FakeSubsCubit extends SubsCubit {
  _FakeSubsCubit(this.ids);

  List<int> ids;
  final deleted = <int>[];

  @override
  SubsState get state => SubsState(profileIds: ids);

  /// 和真的一样：删掉以后列表里就没有它了
  @override
  Future<void> delete(int profileId) async {
    deleted.add(profileId);
    ids = [...ids]..remove(profileId);
    emit(SubsState(profileIds: ids));
  }
}

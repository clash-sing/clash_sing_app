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

import '../../helpers/tv_grow_helper.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// SubsPage 的 TV 分支测试：
/// 1. 空订阅列表末尾固定渲染「添加订阅」入口（`tv-web-import-entry`）；
/// 2. 有订阅时渲染订阅卡片（`tv-sub-card-N`），
///    且当前订阅叠加选中标记（`tv-sub-card-current-N`）；
/// 3. 打开时焦点落在当前订阅上；确认键直接做事，不弹菜单：别的订阅设为当前，当前订阅更新；
/// 4. 卡片最右边竖排「更新」「删除」两颗胶囊：→ 到达、← 回卡片，上下键在胶囊这一列里走。
///
/// 焦点路径都用方向键走，断言焦点在哪一项的子树里（不认内部用的是哪个焦点节点）。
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
  late _FakeItemCubit items;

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
    final subscriptionItemCubit = _FakeItemCubit();
    items = subscriptionItemCubit;
    addTearDown(subscriptionItemCubit.close);

    final subsCubit = _FakeSubsCubit(ids);
    subs = subsCubit;
    // 和真的一样：设为当前以后 ProfileCubit 推出新的当前订阅
    // ignore: invalid_use_of_visible_for_testing_member
    subsCubit.onSelect = (id) => profileCubit.emit(profileCubit.state.copyWith(profileId: id));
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

  testWidgets('空订阅时显示「添加订阅」入口卡片', (tester) async {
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

  /// 焦点是否在 [finder] 这一项（含它的子树）里
  bool focusIn(Finder finder) {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    final targets = finder.evaluate().toSet();
    if (targets.contains(focused)) return true;
    var hit = false;
    focused.visitAncestorElements((e) {
      if (targets.contains(e)) {
        hit = true;
        return false;
      }
      return true;
    });
    return hit;
  }

  Finder tile(int id) => find.byKey(ValueKey('tv-sub-card-$id'), skipOffstage: false);
  Finder update(int id) => find.byKey(ValueKey('tv-sub-update-$id'), skipOffstage: false);
  Finder remove(int id) => find.byKey(ValueKey('tv-sub-delete-$id'), skipOffstage: false);
  final addEntry = find.byKey(const ValueKey('tv-web-import-entry'));

  /// 焦点在卡片本身上（不在它的两颗胶囊上）
  bool onCard(int id) => focusIn(tile(id)) && !focusIn(update(id)) && !focusIn(remove(id));

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }
  }

  const right = LogicalKeyboardKey.arrowRight;
  const left = LogicalKeyboardKey.arrowLeft;
  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const ok = LogicalKeyboardKey.select;

  Finder inDialog(String text) =>
      find.ancestor(of: find.descendant(of: find.byType(AlertDialog), matching: find.text(text)), matching: find.byType(TvListItem));

  testWidgets('打开时焦点落在当前订阅上', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    expect(onCard(2), isTrue);
  });

  testWidgets('别的订阅上按确认键：设为当前，不弹菜单，留在这页，焦点留在这张卡上', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    await press(tester, up);
    expect(onCard(1), isTrue);
    await press(tester, ok);

    expect(subs.selected, [1]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SubsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-sub-card-current-1')), findsOneWidget);
    expect(onCard(1), isTrue);
    expect(items.calls, isEmpty);
  });

  testWidgets('别的订阅上按住确认键（连发）：只设为当前，不接着更新它', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    await press(tester, up);
    await tester.sendKeyDownEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyRepeatEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyUpEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(subs.selected, [1]);
    expect(items.calls, isEmpty);
  });

  testWidgets('「删除」胶囊上按住确认键：确认框打开以后不被连发关掉；手柄和数字键盘的确认键也不连发', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final l10n = S.of(tester.element(find.byType(SubsPage)));

    await press(tester, right);
    await press(tester, down);
    await tester.sendKeyDownEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyRepeatEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyUpEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text(l10n.confirmDelete), findsOneWidget);
    await press(tester, ok);

    // 别的订阅上按住数字键盘的确认键、手柄的 A 键：只设为当前，不接着更新
    for (final key in [LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.gameButtonA]) {
      final target = subs.selected.isEmpty ? 1 : 2;
      await press(tester, left);
      if (target == 1) await press(tester, up);
      if (target == 2) await press(tester, down);
      expect(onCard(target), isTrue);
      await tester.sendKeyDownEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.sendKeyRepeatEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }
    expect(subs.selected, [1, 2]);
    expect(items.calls, isEmpty);
  });

  group('在删除确认框里按住确认键', () {
    Future<void> hold(WidgetTester tester, LogicalKeyboardKey key, int repeats) async {
      await tester.sendKeyDownEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      for (var i = 0; i < repeats; i++) {
        await tester.sendKeyRepeatEvent(key);
        await tester.pumpAndSettle(const Duration(milliseconds: 50));
      }
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    testWidgets('按住「删除」：删掉以后，连发不会把接手焦点的卡片设为当前、也不更新它', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 2);
      await press(tester, right);
      await press(tester, down);
      await press(tester, ok);
      await press(tester, down);
      await hold(tester, ok, 3);

      expect(subs.deleted, [2]);
      expect(onCard(3), isTrue);
      expect(subs.selected, isEmpty);
      expect(items.calls, isEmpty);
    });

    testWidgets('按住「删除」删掉唯一的订阅：焦点交给「添加订阅」，连发不会打开扫码页', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1], currentProfileId: 1);
      await press(tester, right);
      await press(tester, down);
      await press(tester, ok);
      await press(tester, down);
      await hold(tester, ok, 3);

      expect(subs.deleted, [1]);
      expect(focusIn(addEntry), isTrue);
      // 这里的页面没有路由器：真去打开扫码页会报错
      expect(tester.takeException(), isNull);
    });

    testWidgets('按住「取消」：确认框关掉以后，连发不会把它再打开', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
      final l10n = S.of(tester.element(find.byType(SubsPage)));
      await press(tester, right);
      await press(tester, down);
      await press(tester, ok);
      expect(find.text(l10n.confirmDelete), findsOneWidget);
      // 奇数次连发：如果连发会把确认框再打开、再关掉，停下时它是开着的
      await hold(tester, ok, 3);

      expect(find.text(l10n.confirmDelete), findsNothing);
      expect(focusIn(remove(2)), isTrue);
      expect(subs.deleted, isEmpty);
    });
  });

  testWidgets('方向键按住连发照常走，确认键还按着时也一样', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 1);
    // 先按下确认键不松开（更新当前订阅），再按住 ↓
    await tester.sendKeyDownEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyDownEvent(down);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyRepeatEvent(down);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyUpEvent(down);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.sendKeyUpEvent(ok);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(onCard(3), isTrue);
    expect(items.calls, [(1, false)]);
  });

  testWidgets('胶囊拿着焦点时卡片不画描边', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    bool cardRing() => tester.widget<TvSurface>(find.descendant(of: tile(2), matching: find.byType(TvSurface)).first).focused;

    expect(cardRing(), isTrue);
    await press(tester, right);
    expect(focusIn(update(2)), isTrue);
    expect(cardRing(), isFalse);
    await press(tester, left);
    expect(cardRing(), isTrue);
  });

  testWidgets('1.3 倍字号、960×540：不溢出，两颗胶囊一样宽，「更新中」不改变胶囊宽度', (tester) async {
    await bootstrapDb(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    tester.view.physicalSize = const Size(960, 540);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    final before = tester.getSize(update(2)).width;
    expect(tester.getSize(remove(2)).width, before);
    items.put(2, const SubscriptionItemEntry(syncStatus: SyncStatus.loading));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(tester.getSize(update(2)).width, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('当前订阅上按确认键：更新它（失败只写在卡片上，不弹提示条），不弹菜单', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    await press(tester, ok);

    expect(items.calls, [(2, false)]);
    expect(subs.selected, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    expect(onCard(2), isTrue);
  });

  testWidgets('卡片 → 到「更新」，↓ 到「删除」，← 回卡片；「更新」上 ← 也回卡片', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 2);
    final l10n = S.of(tester.element(find.byType(SubsPage)));
    expect(find.descendant(of: update(2), matching: find.text(l10n.tvSubUpdate)), findsOneWidget);
    expect(find.descendant(of: remove(2), matching: find.text(l10n.delete)), findsOneWidget);

    await press(tester, right);
    expect(focusIn(update(2)), isTrue);
    await press(tester, left);
    expect(onCard(2), isTrue);

    await press(tester, right);
    await press(tester, down);
    expect(focusIn(remove(2)), isTrue);
    await press(tester, left);
    expect(onCard(2), isTrue);

    // 胶囊右边没有东西：按 → 停在原地
    await press(tester, right);
    await press(tester, right);
    expect(focusIn(update(2)), isTrue);
  });

  testWidgets('两颗胶囊竖排在卡片最右边', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    final card = tester.getRect(tile(2));
    final u = tester.getRect(update(2));
    final d = tester.getRect(remove(2));
    expect(card.contains(u.center) && card.contains(d.center), isTrue);
    expect(d.top, greaterThan(u.bottom));
    expect(u.left, d.left);
    expect(u.width, d.width);
    expect(card.right - u.right, lessThan(24));
  });

  testWidgets('上下键在胶囊这一列里走：跨到相邻卡片的胶囊，最下面的「删除」往下是「添加订阅」', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 1);

    await press(tester, right);
    expect(focusIn(update(1)), isTrue);
    // 最上面的「更新」往上：停住
    await press(tester, up);
    expect(focusIn(update(1)), isTrue);

    await press(tester, down);
    expect(focusIn(remove(1)), isTrue);
    await press(tester, down);
    expect(focusIn(update(2)), isTrue);
    await press(tester, down, 3);
    expect(focusIn(remove(3)), isTrue);
    await press(tester, up);
    expect(focusIn(update(3)), isTrue);
    await press(tester, up);
    expect(focusIn(remove(2)), isTrue);

    await press(tester, down, 2);
    await press(tester, down);
    expect(focusIn(addEntry), isTrue);
    // 从「添加订阅」往上回到最后一张卡片
    await press(tester, up);
    expect(onCard(3), isTrue);
  });

  testWidgets('卡片上按上下键在卡片之间走，不跑进胶囊', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 1);

    await press(tester, down);
    expect(onCard(2), isTrue);
    await press(tester, down);
    expect(onCard(3), isTrue);
    await press(tester, down);
    expect(focusIn(addEntry), isTrue);
    await press(tester, up, 3);
    expect(onCard(1), isTrue);
  });

  testWidgets('「更新」胶囊：按确认键更新这个订阅（不弹提示条），不管是不是当前的', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);

    await press(tester, up);
    await press(tester, right);
    await press(tester, ok);

    expect(items.calls, [(1, false)]);
    expect(subs.selected, isEmpty);
    expect(focusIn(update(1)), isTrue);
  });

  testWidgets('更新中：胶囊写「更新中」、仍拿着焦点；再按（胶囊或当前卡片）不重复发起', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final l10n = S.of(tester.element(find.byType(SubsPage)));

    await press(tester, right);
    items.put(2, const SubscriptionItemEntry(syncStatus: SyncStatus.loading));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.descendant(of: update(2), matching: find.text(l10n.tvSubUpdating)), findsOneWidget);
    expect(find.descendant(of: update(2), matching: find.text(l10n.tvSubUpdate)), findsNothing);
    expect(focusIn(update(2)), isTrue);

    await press(tester, ok);
    expect(items.calls, isEmpty);
    expect(focusIn(update(2)), isTrue);

    await press(tester, left);
    await press(tester, ok);
    expect(items.calls, isEmpty);
    expect(onCard(2), isTrue);

    // 别的订阅不受影响
    expect(find.descendant(of: update(1), matching: find.text(l10n.tvSubUpdate)), findsOneWidget);

    // 更新完（这次失败了）：又写「更新」，能再按
    items.put(2, const SubscriptionItemEntry(syncStatus: SyncStatus.error));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.descendant(of: update(2), matching: find.text(l10n.tvSubUpdate)), findsOneWidget);
    await press(tester, right);
    await press(tester, ok);
    expect(items.calls, [(2, false)]);
  });

  BorderRadius? radiusOf(WidgetTester tester, Finder finder) =>
      tester.widget<TvSurface>(find.descendant(of: finder, matching: find.byType(TvSurface)).first).radius;
  const big = Radius.circular(Tiles.outer);
  const small = Radius.circular(Tiles.inner);
  const top = BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small);
  const bottom = BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big);

  testWidgets('订阅拼成一组拼块，「添加订阅」单独一块', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);

    final a = tile(1);
    final b = tile(2);
    expect(radiusOf(tester, a), top);
    expect(radiusOf(tester, b), bottom);
    expect(radiusOf(tester, addEntry), const BorderRadius.all(big));
    expect(tester.getRect(b).top - tester.getRect(a).bottom, Tiles.gap);
    expect(tester.getRect(addEntry).top - tester.getRect(b).bottom, TvStyle.gap);
  });

  testWidgets('「删除」胶囊：要再确认一次，焦点先在「取消」上，取消不删，确认才删', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    final l10n = S.of(tester.element(find.byType(SubsPage)));

    await press(tester, right);
    await press(tester, down);
    await press(tester, ok);
    expect(find.text(l10n.confirmDelete), findsOneWidget);
    expect(focusIn(inDialog(l10n.cancel)), isTrue);
    // 「删除」单独一块，不和「取消」拼在一起
    expect(radiusOf(tester, inDialog(l10n.cancel)), const BorderRadius.all(big));
    expect(radiusOf(tester, inDialog(l10n.delete)), const BorderRadius.all(big));
    await press(tester, ok);
    expect(subs.deleted, isEmpty);
    expect(find.text(l10n.confirmDelete), findsNothing);
    // 取消以后焦点回到「删除」胶囊上
    expect(focusIn(remove(2)), isTrue);

    await press(tester, ok);
    await press(tester, down);
    expect(focusIn(inDialog(l10n.delete)), isTrue);
    await press(tester, ok);
    expect(subs.deleted, [2]);
  });

  group('删掉一个订阅：焦点交给下一张卡片，没有下一张交给上一张，一个都不剩时交给「添加订阅」', () {
    /// 从拿着焦点的卡片出发，用方向键走到「删除」并确认
    Future<void> deleteFocused(WidgetTester tester) async {
      await press(tester, right);
      await press(tester, down);
      await press(tester, ok);
      await press(tester, down);
      await press(tester, ok);
    }

    testWidgets('中间的', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2, 3], currentProfileId: 2);
      expect(onCard(2), isTrue);
      await deleteFocused(tester);
      expect(subs.deleted, [2]);
      expect(onCard(3), isTrue);
    });

    testWidgets('最后一个', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
      await deleteFocused(tester);
      expect(subs.deleted, [2]);
      expect(onCard(1), isTrue);
    });

    testWidgets('唯一的一个', (tester) async {
      await bootstrapDb(tester);
      await pumpSubs(tester, ids: [1], currentProfileId: 1);
      await deleteFocused(tester);
      expect(subs.deleted, [1]);
      expect(focusIn(addEntry), isTrue);
    });
  });

  testWidgets('订阅很多、当前的那个在一屏以外：打开时焦点仍落在它上面，列表滚到它，整张卡片看得见', (tester) async {
    await bootstrapDb(tester);
    final ids = [for (var i = 1; i <= 30; i++) i];
    await pumpSubs(tester, ids: ids, currentProfileId: 30);

    expect(onCard(30), isTrue);
    final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    final card = tester.getRect(tile(30));
    expect(screen.contains(card.topLeft) && screen.contains(card.bottomRight - const Offset(1, 1)), isTrue,
        reason: '当前订阅的卡片在 $card，屏幕是 $screen');
  });

  testWidgets('打开时滚到的当前订阅不贴着屏幕的边，上下都露出相邻的卡片', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [for (var i = 1; i <= 30; i++) i], currentProfileId: 15);

    expect(onCard(15), isTrue);
    final list = tester.getRect(find.byType(ListView));
    final half = tester.getSize(tile(15)).height / 2;
    expect(tester.getRect(tile(15)).top - list.top, greaterThan(half));
    expect(list.bottom - tester.getRect(tile(15)).bottom, greaterThan(half));
  });

  testWidgets('当前订阅本来就整张看得见：打开时列表不滚', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [for (var i = 1; i <= 30; i++) i], currentProfileId: 4);

    expect(onCard(4), isTrue);
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 0);
  });

  testWidgets('当前订阅从别处换了：焦点留在原来那张卡上，不丢', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 2);
    await press(tester, up);
    expect(onCard(1), isTrue);

    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(onCard(1), isTrue);
  });

  testWidgets('页边是安全区：卡片离屏幕左边 48；拿到焦点的卡片放大后不被列表的边切掉', (tester) async {
    await bootstrapDb(tester);
    await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);
    final card = find.byKey(const ValueKey('tv-sub-card-1'));
    expect(tester.getRect(card).left, 48);
    expect(onCard(1), isTrue);
    expect(paintedRectOf(tester, card).width, greaterThan(tester.getSize(card).width));
    expectNotClipped(tester, card);
  });

}

/// 手工构造 profileIds，绕过真实 build 中的仓库依赖
/// （基类构造仍经 sl 读一次仓库，测试已注册内存库）
class _FakeSubsCubit extends SubsCubit {
  _FakeSubsCubit(this.ids);

  List<int> ids;
  final deleted = <int>[];
  final selected = <int>[];
  void Function(int id)? onSelect;

  @override
  SubsState get state => SubsState(profileIds: ids);

  /// 和真的一样：删掉以后列表里就没有它了
  @override
  Future<void> delete(int profileId) async {
    deleted.add(profileId);
    ids = [...ids]..remove(profileId);
    emit(SubsState(profileIds: ids));
  }

  @override
  void select(int profileId) {
    selected.add(profileId);
    onSelect?.call(profileId);
  }
}

/// 只记下发起了哪些更新（订阅、弹不弹提示条），不真的去抓；[put] 摆出更新中、更新失败这类状态
class _FakeItemCubit extends SubscriptionItemCubit {
  final calls = <(int, bool)>[];

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    calls.add((profileId, toast));
    return true;
  }

  void put(int profileId, SubscriptionItemEntry entry) =>
      // ignore: invalid_use_of_visible_for_testing_member
      emit(SubscriptionItemsState(items: {...state.items, profileId: entry}));
}

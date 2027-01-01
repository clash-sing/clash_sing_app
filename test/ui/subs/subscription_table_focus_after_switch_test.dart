import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';
import '../widgets/subscription_row_harness.dart' show kRowConfigJson;
import 'subs_page_tv_harness.dart' show FakeItemCubit, FakeSubsCubit;

/// 换当前订阅只换选中的是哪一个，不写库、不合并配置。
class _Profile extends ProfileCubit {
  _Profile({required super.vpnBloc, required super.initialProfileId});

  @override
  Future<void> select(int profileId) async => emit(state.copyWith(profileId: profileId));
}

class _Subs extends FakeSubsCubit {
  _Subs(super.ids, this.profile);

  final ProfileCubit profile;

  @override
  void select(int profileId) => profile.select(profileId);
}

/// 鼠标操作的平台上换当前订阅：选中的底色滑过几行以后，每一行仍然能接键盘焦点。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  const ids = [1, 2, 3, 4];

  late AppDatabase db;
  late ProfileRepository repository;
  setUpAll(() async {
    db = AppDatabase(NativeDatabase.memory());
    repository = ProfileRepository(db: db);
    await repository.ready;
  });
  tearDownAll(() => db.close());

  /// 四个订阅，当前的是第 1 个。
  Future<void> open(WidgetTester tester, {bool still = false}) async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 660);
    addTearDown(tester.view.reset);
    final vpn = RecordingVpnBloc();
    addTearDown(vpn.close);
    final profile = _Profile(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    final items = FakeItemCubit();
    addTearDown(items.close);
    for (final id in ids) {
      items.put(
        SubscriptionItemEntry(
          profile: ProfileEntry(id: id, userOrder: id, name: '示例订阅 $id', url: 'https://example.com/sub/$id'),
          singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
          syncStatus: SyncStatus.success,
        ),
      );
    }
    sl.registerSingleton<ProfileRepository>(repository);
    addTearDown(sl.reset);
    final subs = _Subs(ids, profile);
    addTearDown(subs.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
          BlocProvider<SubsCubit>.value(value: subs),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: child!,
          ),
          home: const DesktopShellScope(child: SubsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder row(int id) => find.byKey(ValueKey('subscription-row-$id'));

  bool onRow(int id) {
    final focus = FocusManager.instance.primaryFocus?.context;
    return focus != null &&
        find.descendant(of: row(id), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
  }

  Future<void> tab(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }

  Future<void> walkTo(WidgetTester tester, int id) async {
    for (var i = 0; i < 12 && !onRow(id); i++) {
      await tab(tester);
    }
    expect(onRow(id), isTrue, reason: '测试的前提');
  }

  Future<void> click(WidgetTester tester, int id) =>
      tester.tap(row(id), kind: PointerDeviceKind.mouse);

  /// 等选中的底色滑完。[slides] 是应当看得到它滑过前三行。
  Future<void> finishSwitch(WidgetTester tester, {bool slides = true}) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    for (final id in [1, 2, 3]) {
      expect(
        find.descendant(of: row(id), matching: find.byKey(const ValueKey('copy'))),
        slides ? findsOneWidget : findsNothing,
        reason: '第 $id 行（测试的前提）',
      );
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: row(3), matching: find.text('当前')), findsOneWidget, reason: '换到了第 3 个');
  }

  Future<void> expectFocusWorks(WidgetTester tester, int id) async {
    expect(onRow(id), isTrue, reason: '滑完以后焦点应当还在第 $id 行上');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('删除订阅'), findsOneWidget, reason: 'Shift+F10 应当打开这一行的菜单');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('删除订阅'), findsNothing);
    // 转一整圈：每一行都停得上去
    final reached = <int>{};
    for (var i = 0; i < 12; i++) {
      reached.addAll(ids.where(onRow));
      await tab(tester);
    }
    expect(reached, ids.toSet(), reason: '每一行用 Tab 都应当停得上去');
  }

  testWidgets('焦点在要换到的那一行，按回车换过去：焦点还在，菜单键和 Tab 照常', (tester) async {
    await open(tester);
    await walkTo(tester, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishSwitch(tester);
    await expectFocusWorks(tester, 3);
  }, variant: desktop);

  for (final (id, which) in [(1, '原来选中的'), (2, '滑动经过的'), (3, '新选中的'), (4, '没有经过的')]) {
    testWidgets('焦点在$which那一行，鼠标点第 3 行换过去：焦点还在，菜单键和 Tab 照常', (tester) async {
      await open(tester);
      await walkTo(tester, id);
      await click(tester, 3);
      await finishSwitch(tester);
      await expectFocusWorks(tester, id);
    }, variant: desktop);
  }

  testWidgets('还没滑完又换回去：焦点还在，菜单键和 Tab 照常', (tester) async {
    await open(tester);
    await walkTo(tester, 2);
    await click(tester, 4);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await click(tester, 3);
    await tester.pumpAndSettle();
    await expectFocusWorks(tester, 2);
  }, variant: desktop);

  testWidgets('系统关了动画：换过去以后焦点还在，菜单键和 Tab 照常', (tester) async {
    await open(tester, still: true);
    await walkTo(tester, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishSwitch(tester, slides: false);
    await expectFocusWorks(tester, 3);
  }, variant: desktop);
}

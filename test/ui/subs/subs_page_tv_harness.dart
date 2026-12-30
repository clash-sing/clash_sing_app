import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// 电视订阅页的测试台：订阅页是两个分支里的一个（另一个是只有一颗按钮的「主屏」），
/// 「添加订阅」推入的扫码页换成一个空页。画布 960×540。
class SubsTvHarness {
  SubsTvHarness._(this.subs, this.items, this.router, this._branch);

  final FakeSubsCubit subs;
  final FakeItemCubit items;
  final GoRouter router;
  final ValueNotifier<int> _branch;

  /// 换到别的分支（0 是主屏，1 是订阅页）
  Future<void> showBranch(WidgetTester tester, int index) async {
    _branch.value = index;
    await settleFrames(tester);
  }
}

/// 扫码页的替身
const importPageKey = ValueKey('示例扫码页');

/// 走完页面切换、对话框和焦点放大的动画（次数有限）
Future<void> settleFrames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.sendKeyEvent(key);
    await settleFrames(tester);
  }
}

Future<SubsTvHarness> pumpSubsTv(
  WidgetTester tester, {
  required List<int> ids,
  required int currentId,
  Map<int, String> names = const {},
  double textScale = 1,
  Locale? locale,
  ThemeData? theme,
}) async {
  SettingsStorage.mockInit();
  CsSettingsStorage.mockInit();
  CoreStorage.mockInit();
  tester.view.physicalSize = const Size(960, 540);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(resetTvMode);
  await setTvMode(true);

  late final AppDatabase db;
  await tester.runAsync(() async {
    db = AppDatabase(NativeDatabase.memory());
    final profiles = ProfileRepository(db: db);
    await profiles.ready;
    sl.registerSingleton<ProfileRepository>(profiles);
  });
  addTearDown(() async {
    sl.reset();
    await db.close();
  });

  final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
  addTearDown(vpnBloc.close);
  final profile = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: currentId);
  addTearDown(profile.close);
  final items = FakeItemCubit();
  addTearDown(items.close);
  names.forEach(items.putName);
  final subs = FakeSubsCubit(ids);
  addTearDown(subs.close);
  final branch = ValueNotifier<int>(1);
  addTearDown(branch.dispose);

  Widget pane(int index, int active, Widget child) => Offstage(
        offstage: index != active,
        child: TickerMode(enabled: index == active, child: child),
      );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => ValueListenableBuilder<int>(
          valueListenable: branch,
          builder: (_, active, _) => TvFocusScope(
            activeKey: active,
            child: Stack(
              children: [
                pane(0, active, Center(child: TextButton(onPressed: () {}, child: const Text('主屏')))),
                pane(1, active, const SubsPage()),
              ],
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRouter.tvWebImport,
        builder: (_, _) => Scaffold(
          key: importPageKey,
          body: TextButton(autofocus: true, onPressed: () {}, child: const Text('示例按钮')),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<VpnBloc>.value(value: vpnBloc),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<SubscriptionItemCubit>.value(value: items),
        BlocProvider<SubsCubit>.value(value: subs),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: locale,
        theme: theme,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
      ),
    ),
  );
  await settleFrames(tester);
  return SubsTvHarness._(subs, items, router, branch);
}

/// 订阅列表放在内存里，[replace] 摆出「别处加了、删了订阅」
class FakeSubsCubit extends SubsCubit {
  FakeSubsCubit(this.ids);

  final selected = <int>[];

  @override
  void select(int profileId) => selected.add(profileId);

  List<int> ids;
  final deleted = <int>[];

  /// 从确认删除到卡片消失隔多久（真的删除当前订阅时要先写好配置）
  Duration deleteDelay = Duration.zero;

  @override
  SubsState get state => SubsState(profileIds: ids);

  void replace(List<int> next) {
    ids = next;
    emit(SubsState(profileIds: ids));
  }

  @override
  Future<void> delete(int profileId) async {
    deleted.add(profileId);
    if (deleteDelay > Duration.zero) await Future<void>.delayed(deleteDelay);
    replace([...ids]..remove(profileId));
  }
}

class FakeItemCubit extends SubscriptionItemCubit {
  void put(SubscriptionItemEntry entry) => putMissing(entry.copyWith(singBox: entry.singBox ?? _config));

  /// 配置文件读不出来的条目（没有 singBox）
  void putMissing(SubscriptionItemEntry entry) =>
      emit(SubscriptionItemsState(items: {...state.items, entry.profile!.id: entry}));

  static final _config = SingBox.fromJson({
    'dns': <String, dynamic>{},
    'inbounds': <dynamic>[],
    'route': <String, dynamic>{},
    'outbounds': <dynamic>[],
  });

  final synced = <int>[];

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    synced.add(profileId);
    return true;
  }

  void putName(int id, String name) {
    final profile = ProfileEntry(id: id, userOrder: id, name: name, url: 'https://example.com/sub');
    put(SubscriptionItemEntry(profile: profile, syncStatus: SyncStatus.success));
  }
}

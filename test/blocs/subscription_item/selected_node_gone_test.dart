import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 更新当前订阅以后，正在用的节点不在新的内容里了：说一句换成了别的节点。
void main() {
  String config(List<String> nodes, {List<String>? inner}) => jsonEncode({
    'dns': <String, dynamic>{},
    'inbounds': <dynamic>[],
    'route': <String, dynamic>{},
    'outbounds': [
      {'type': 'selector', 'tag': 'proxy', 'outbounds': [if (inner != null) 'inner', ...nodes]},
      if (inner != null) {'type': 'selector', 'tag': 'inner', 'outbounds': inner},
      for (final (i, tag) in [...nodes, ...?inner].indexed)
        {'type': 'socks', 'tag': tag, 'server': '192.0.2.1', 'server_port': i + 1},
    ],
  });

  /// 放一个订阅（内容是 [before]，选着 [selected]），更新成 [after]，更新 [times] 次。
  Future<void> run(
    WidgetTester tester, {
    required String before,
    required String after,
    required Map<String, String> selected,
    bool current = true,
    int times = 1,
  }) async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: const Locale('zh'),
        localizationsDelegates: const [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: const Scaffold(),
      ),
    );
    final cubit = SubscriptionItemCubit(
      fetcher: (profile) async => SubscriptionFetchResult(
        singBox: SingBox.fromJson(jsonDecode(after) as Map<String, dynamic>),
        name: profile.name,
        outboundsCount: 2,
        lastUpdated: 1700000000000,
        subscribeUrl: profile.url,
        webPageUrl: '',
        isLocalFile: false,
        skippedOutbounds: const [],
      ),
    );
    addTearDown(cubit.close);
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('selected_node_gone');
      mockPathProviderChannel(dir.path);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = ProfileRepository(db: db, pathOf: testProfilePathOf(dir.path));
      await repo.ready;
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl
        ..registerSingleton<ProfileRepository>(repo)
        ..registerSingleton<AppendRuleRepository>(rules)
        ..registerSingleton<VpnBloc>(VpnBloc(singBox: NoopFlutterSingBox()));
      addTearDown(() async {
        await sl.reset();
        await db.close();
        await dir.delete(recursive: true);
      });
      final id = await repo.addProfile(
        entry: const ProfileEntry(id: 0, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
        configJson: before,
      );
      sl.registerSingleton<ProfileCubit>(ProfileCubit(vpnBloc: sl<VpnBloc>(), initialProfileId: current ? id : id + 1));
      SettingsStorage().rememberSelectedOutbounds(id, selected);
      for (var i = 0; i < times; i++) {
        expect(await cubit.sync(id), isTrue);
        await cubit.applied;
        if (i < times - 1) scaffoldMessengerKey.currentState!.clearSnackBars();
      }
    });
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Finder toast(String node) => find.text('节点「$node」不在更新后的订阅里，已换成别的节点');
  final anyToast = find.textContaining('已换成别的节点');

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 12));
    await tester.pumpAndSettle();
  }

  testWidgets('选着的节点没有了：说一句，写出是哪个节点', (tester) async {
    await run(tester, before: config(['node-a', 'node-b']), after: config(['node-b', 'node-c']), selected: {'proxy': 'node-a'});
    expect(toast('node-a'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('选着的是里面一层组的节点，它没有了：写那个节点', (tester) async {
    await run(
      tester,
      before: config(['node-b'], inner: ['node-x', 'node-y']),
      after: config(['node-b'], inner: ['node-y']),
      selected: {'proxy': 'inner', 'inner': 'node-x'},
    );
    expect(toast('node-x'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('选着的节点还在，别的节点变了：不说', (tester) async {
    await run(
      tester,
      before: config(['node-a', 'node-b'], inner: ['node-x', 'node-y']),
      after: config(['node-a', 'node-c'], inner: ['node-y']),
      // 里面那一层记着的节点没有了，但现在用的不是那一层
      selected: {'proxy': 'node-a', 'inner': 'node-x'},
    );
    expect(anyToast, findsNothing);
  });

  testWidgets('只是换了顺序：不说', (tester) async {
    await run(
      tester,
      before: config(['node-a', 'node-b', 'node-c']),
      after: config(['node-c', 'node-b', 'node-a']),
      selected: {'proxy': 'node-a'},
    );
    expect(anyToast, findsNothing);
  });

  testWidgets('不是当前订阅：不说', (tester) async {
    await run(
      tester,
      before: config(['node-a', 'node-b']),
      after: config(['node-b']),
      selected: {'proxy': 'node-a'},
      current: false,
    );
    expect(anyToast, findsNothing);
  });

  testWidgets('没连接时再更新一次：说过的不再说', (tester) async {
    await run(
      tester,
      before: config(['node-a', 'node-b']),
      after: config(['node-b']),
      selected: {'proxy': 'node-a'},
      times: 2,
    );
    expect(anyToast, findsNothing);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/mobile/subscription_page_mobile.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

const _config = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

/// 第一个订阅加好后的那句提示：鼠标操作的平台上窗口再窄也是带侧栏的桌面框架，
/// 没有右下角的电源键，不提它。
void main() {
  final openedDbs = <AppDatabase>[];

  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    resetDownloadPolicyChain();
  });

  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  Future<ProfileRepository> bootstrapDb(WidgetTester tester) async {
    late final ProfileRepository profiles;
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp('first_subscription_hint_test');
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      profiles = ProfileRepository(db: db, pathOf: testProfilePathOf(tmpDir.path));
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      openedDbs.add(db);
    });
    return profiles;
  }

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 100 && !condition(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    if (!condition()) fail('等待超时');
  }

  testWidgets('Windows 窄窗口、还没有订阅：保存成功后提示下一步可以连接，不提右下角的电源键', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 700);
      addTearDown(tester.view.reset);
      final profiles = await bootstrapDb(tester);
      final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
      addTearDown(vpnBloc.close);
      final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
      addTearDown(profileCubit.close);
      sl.registerSingleton<ProfileCubit>(profileCubit);
      final items = SubscriptionItemCubit();
      addTearDown(items.close);
      sl.registerSingleton<SubscriptionItemCubit>(items);
      final subs = SubsCubit();
      addTearDown(subs.close);
      sl.registerSingleton<SubsCubit>(subs);

      Future<SubscriptionFetchResult> fetch({required Uri link, String? name, String? userAgent}) => Future.value(
        SubscriptionFetchResult(
          singBox: SingBox.fromJson(jsonDecode(_config) as Map<String, dynamic>),
          name: '示例订阅',
          outboundsCount: 0,
          lastUpdated: 0,
          subscribeUrl: link.toString(),
          webPageUrl: '',
          isLocalFile: false,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const ValueKey('open-page'),
                onPressed: () => Navigator.of(context).push(
                  DesktopDialogPage<void>(
                    maxHeight: 680,
                    child: BlocProvider(
                      create: (_) => AddSubscriptionCubit(fetch: fetch),
                      child: const SubscriptionPageMobile(profileId: null),
                    ),
                  ).createRoute(context),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-page')));
      await tester.pumpAndSettle();
      final l10n = S.of(tester.element(find.byKey(const ValueKey('subscription-link'))));
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://example.com/sub');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-subscription')));
      await tester.pump();
      await waitFor(tester, () => profiles.getProfiles().isNotEmpty && find.byType(SnackBar).evaluate().isNotEmpty);
      expect(find.text(l10n.addedTapPower), findsNothing, reason: '桌面框架里没有右下角的电源键');
      expect(find.text(l10n.subscriptionAddedNext), findsWidgets);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

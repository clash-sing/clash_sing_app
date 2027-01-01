import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 最小可直解的 sing-box JSON。
const kRowConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

/// 订阅的名字（示例）。
const kRowName = 'sub-a';

/// 这个平台的订阅页里的一个订阅：触控的平台是一块，鼠标操作的平台是表格里的一行。
Widget subscriptionRow(int id, {VoidCallback? onTap}) => isDesktopPlatform
    ? LayoutBuilder(
        builder: (context, box) => SubscriptionTableRow(
          profileId: id,
          columns: SubscriptionColumns.of(context, box.maxWidth),
          onTap: (_) => onTap?.call(),
          onDelete: () {},
        ),
      )
    : SubscriptionItem(profileId: id, onTap: onTap ?? () {});

/// [subscriptionRow] 画出来的那一个。
Finder get subscriptionRowFinder => find.byType(isDesktopPlatform ? SubscriptionTableRow : SubscriptionItem);

/// 鼠标停到这一行的订阅名上：行尾的键这时才出现。
Future<void> hoverSubscriptionRow(WidgetTester tester, Finder name) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(name));
  await tester.pumpAndSettle();
}

/// 搭一个内存库、放一条订阅，把这一条订阅画出来（[subscriptionRow]），等它加载完。
///
/// [configMissing] 为真时放好以后删掉这条订阅的配置文件（库里的行还在），等的是加载失败。
/// [onTap] 是点了这一行。
///
/// 存储的初始化和收尾都登记在这里（用 addTearDown），用例里不用再写。
Future<({SubscriptionItemCubit cubit, int id})> pumpSubscriptionRow(
  WidgetTester tester, {
  String? webPageUrl,
  ProfileFetcher? fetcher,
  Locale locale = const Locale('zh'),
  ProfileEntry? entry,
  bool configMissing = false,
  VoidCallback? onTap,
}) async {
  SettingsStorage.mockInit();
  CsSettingsStorage.mockInit();
  CoreStorage.mockInit();
  late final ProfileRepository profiles;
  late final AppDatabase db;
  await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('subscription_row');
    mockPathProviderChannel(dir.path);
    db = AppDatabase(NativeDatabase.memory());
    profiles = ProfileRepository(db: db, pathOf: testProfilePathOf(dir.path));
    await profiles.ready;
    sl.registerSingleton<ProfileRepository>(profiles);
    await profiles.addProfile(
      entry: entry ?? ProfileEntry(id: 0, userOrder: 0, name: kRowName, url: 'https://example.com/sub', webPageUrl: webPageUrl),
      configJson: kRowConfigJson,
    );
    if (configMissing) await File(testProfilePath(dir.path, profiles.getProfiles().single.id)).delete();
  });
  addTearDown(() async {
    await sl.reset();
    await db.close();
  });
  final id = profiles.getProfiles().single.id;

  final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
  addTearDown(vpnBloc.close);
  final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
  addTearDown(profileCubit.close);
  final cubit = SubscriptionItemCubit(fetcher: fetcher);
  addTearDown(cubit.close);
  sl.registerSingleton<VpnBloc>(vpnBloc);
  sl.registerSingleton<ProfileCubit>(profileCubit);

  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<ProfileCubit>.value(value: profileCubit),
        BlocProvider<SubscriptionItemCubit>.value(value: cubit),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: SingleChildScrollView(child: subscriptionRow(id, onTap: onTap)),
        ),
        locale: locale,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
      ),
    ),
  );
  if (configMissing) {
    await waitUntil(tester, () => cubit.state.entryOf(id)?.syncStatus == SyncStatus.error);
  } else {
    await waitUntil(tester, () => find.text(kRowName).evaluate().isNotEmpty);
  }
  await tester.pumpAndSettle();
  return (cubit: cubit, id: id);
}

/// 真实的事件循环和测试的假时钟交替往前走，直到 [condition] 成立（读库、读文件在真实的事件循环里）。
Future<void> waitUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 100 && !condition(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  if (!condition()) fail('等了 100 次，条件还没有成立');
}

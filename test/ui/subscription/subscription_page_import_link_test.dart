import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/common/import_link_service.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/mobile/subscription_page_mobile.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 一键导入打开添加订阅页：链接和名字预先填好，保存仍要用户自己点。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
  });

  Future<void> pumpAddPage(WidgetTester tester, {ImportLink? importLink}) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);

    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionPage(profileId: null, importLink: importLink),
        locale: const Locale('zh'),
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, String key) =>
      tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text;

  testWidgets('带着一键导入的链接打开：订阅链接和名称已经填好', (tester) async {
    await pumpAddPage(tester, importLink: (url: 'https://example.com/sub', name: '示例订阅'));
    expect(fieldText(tester, 'subscription-link'), 'https://example.com/sub');
    expect(fieldText(tester, 'subscription-name'), '示例订阅');
  });

  testWidgets('一键导入没给名字：名称留空，由保存时照常取名', (tester) async {
    await pumpAddPage(tester, importLink: (url: 'https://example.com/sub', name: null));
    expect(fieldText(tester, 'subscription-link'), 'https://example.com/sub');
    expect(fieldText(tester, 'subscription-name'), '');
  });

  testWidgets('普通的添加：两栏都是空的', (tester) async {
    await pumpAddPage(tester);
    expect(fieldText(tester, 'subscription-link'), '');
    expect(fieldText(tester, 'subscription-name'), '');
  });

  testWidgets('保存成功、等着关页的时候不放行返回：新来的一键导入叠在上面，不会把它替换掉', (tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(
          path: AppRouter.editSub,
          builder: (_, state) => SubscriptionPage(profileId: null, importLink: AppRouter.importLinkOf(state.extra)),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
      ),
    );
    openImportLink(router, (url: 'https://example.com/a', name: null));
    await tester.pumpAndSettle();
    final route = ModalRoute.of(tester.element(find.byType(SubscriptionPageMobile)))!;
    expect(route.popDisposition, RoutePopDisposition.pop, reason: '预填的内容不算改过');

    // 保存成功、要求关页的这一帧画完后，关页之前来了第二条链接
    var closed = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => openImportLink(router, (url: 'https://example.com/b', name: null)));
    (tester.state(find.byType(SubscriptionPageMobile)) as CloseOwnRouteWhenShown).closeOwnRouteWhenShown(
      onClosed: () => closed++,
    );
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/b'), findsOneWidget);
    expect(closed, 0, reason: '第一页被盖着，还没关；被替换掉的话这里已经调用过');
    expect(route.isActive, isTrue);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(closed, 1);
  });

  test('路由的 extra 是一键导入的链接时取出来，别的 extra 不算', () {
    const link = (url: 'https://example.com/sub', name: '示例订阅');
    expect(AppRouter.importLinkOf(link), link);
    for (final extra in [null, AppRouter.fromSubscriptionsPage, 'https://example.com/sub', 42]) {
      expect(AppRouter.importLinkOf(extra), isNull, reason: '$extra');
    }
  });
}

import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/common/import_link_service.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// 添加页的替身。[busy] 为真的那个链接的页面挡着返回：和真的添加页一样，
  /// 有没保存的修改、或正在保存时 PopScope 不放行
  GoRouter buildRouter({String? busy}) => GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('home')),
      GoRoute(
        path: AppRouter.editSub,
        builder: (_, state) {
          final url = AppRouter.importLinkOf(state.extra)?.url ?? '';
          return PopScope(canPop: url != busy, child: Text('add:$url'));
        },
      ),
    ],
  );

  testWidgets('连续来了两条：只留一个添加页，显示后到的那条；返回回到原来的页面', (tester) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    ImportLink link(String url) => (url: url, name: null);
    openImportLink(router, link('https://example.com/a'));
    await tester.pumpAndSettle();
    openImportLink(router, link('https://example.com/b'));
    await tester.pumpAndSettle();
    expect(find.text('add:https://example.com/b'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('普通的添加页在上面时来了一条：叠在上面，不替换用户自己打开的页面', (tester) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push(AppRouter.editSub);
    await tester.pumpAndSettle();

    openImportLink(router, (url: 'https://example.com/a', name: null));
    await tester.pumpAndSettle();
    expect(find.text('add:https://example.com/a'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('add:'), findsOneWidget);
  });

  testWidgets('一键导入打开的添加页改过了、或正在保存：不替换它，新的叠在上面；返回回到它', (tester) async {
    final router = buildRouter(busy: 'https://example.com/a');
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    openImportLink(router, (url: 'https://example.com/a', name: null));
    await tester.pumpAndSettle();
    openImportLink(router, (url: 'https://example.com/b', name: null));
    await tester.pumpAndSettle();
    expect(find.text('add:https://example.com/b'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('add:https://example.com/a'), findsOneWidget);
  });

  testWidgets('一键导入打开的添加页上面开着面板（例如「放弃修改？」）：不替换，新的叠在上面，面板和下面的页都留着', (tester) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    openImportLink(router, (url: 'https://example.com/a', name: null));
    await tester.pumpAndSettle();
    final pageContext = tester.element(find.text('add:https://example.com/a'));
    showDialog<void>(context: pageContext, useRootNavigator: true, builder: (_) => const Text('sheet'));
    await tester.pumpAndSettle();

    openImportLink(router, (url: 'https://example.com/b', name: null));
    await tester.pumpAndSettle();
    expect(find.text('add:https://example.com/b'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
    expect(find.text('add:https://example.com/a', skipOffstage: false), findsOneWidget);
  });

  group('鼠标操作的平台：添加页是一块对话框（DesktopDialogPage）', () {
    final windows = TargetPlatformVariant.only(TargetPlatform.windows);

    GoRouter buildDesktopRouter() => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(
          path: AppRouter.editSub,
          pageBuilder: (_, state) => DesktopDialogPage<void>(
            key: state.pageKey,
            child: Text('add:${AppRouter.importLinkOf(state.extra)?.url ?? ''}'),
          ),
        ),
      ],
    );

    testWidgets('连续来了两条：只留一块对话框，显示后到的那条；关掉一次回到原来的页面', (tester) async {
      final router = buildDesktopRouter();
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));

      openImportLink(router, (url: 'https://example.com/a', name: null));
      await tester.pumpAndSettle();
      openImportLink(router, (url: 'https://example.com/b', name: null));
      await tester.pumpAndSettle();
      expect(find.text('add:https://example.com/b'), findsOneWidget);
      expect(find.text('add:https://example.com/a', skipOffstage: false), findsNothing);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.textContaining('add:', skipOffstage: false), findsNothing);
      expect(find.text('home'), findsOneWidget);
    }, variant: windows);

    testWidgets('对话框上面开着面板：不替换，新的叠在上面，面板和下面的对话框都留着', (tester) async {
      final router = buildDesktopRouter();
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));

      openImportLink(router, (url: 'https://example.com/a', name: null));
      await tester.pumpAndSettle();
      final pageContext = tester.element(find.text('add:https://example.com/a'));
      showDialog<void>(context: pageContext, useRootNavigator: true, builder: (_) => const Text('sheet'));
      await tester.pumpAndSettle();

      openImportLink(router, (url: 'https://example.com/b', name: null));
      await tester.pumpAndSettle();
      expect(find.text('add:https://example.com/b'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('sheet'), findsOneWidget);
      expect(find.text('add:https://example.com/a', skipOffstage: false), findsOneWidget);
    }, variant: windows);
  });
}

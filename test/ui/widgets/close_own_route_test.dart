import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 异步的事做完以后关掉「这一页」：上面盖着另一页（例如等结果时一键导入打开的添加页）时，
/// 那一页和它弹出的东西都不能被连带关掉。
void main() {
  /// 一页一个路由：`/own` 是做异步的事的那一页，`/later` 是等结果时盖上来的另一页
  GoRouter buildRouter(Widget own) => GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('base'))),
      GoRoute(path: '/own', builder: (_, _) => own),
      GoRoute(path: '/later', builder: (_, _) => const Scaffold(body: Text('later'))),
    ],
  );

  testWidgets('上面盖着另一页、那一页开着对话框：什么都不关，返回 false', (tester) async {
    late BuildContext ownContext;
    final router = buildRouter(
      Builder(
        builder: (context) {
          ownContext = context;
          return const Scaffold(body: Text('own'));
        },
      ),
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();
    final laterContext = tester.element(find.text('later'));
    showDialog<void>(context: laterContext, builder: (_) => const AlertDialog(content: Text('later dialog')));
    await tester.pumpAndSettle();

    expect(closeOwnRoute(ownContext), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('later dialog'), findsOneWidget, reason: '盖在上面那一页的对话框是它的事，不能替它关掉');
    expect(find.text('later'), findsOneWidget);
  });

  testWidgets('上面盖着另一页时等它关掉、这一页回到最上面再关，关掉以后才调用 onClosed', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();

    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    expect(find.text('later'), findsOneWidget);
    expect(closed, 0, reason: '这一页还盖着，没关');

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('own'), findsNothing);
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('上面没有别的页：画完这一帧就关掉并调用 onClosed', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();

    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pump();
    expect(closed, 1);
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
  });

  testWidgets('另一页刚打开、导航还没重建时要求关页：那一页不丢，这一页等它关掉再关', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();

    // 一键导入打开的页已经进了路由表，还没画出来；这时保存的结果回来了
    router.push('/later');
    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    expect(find.text('later'), findsOneWidget, reason: '后打开的那一页不能被连带删掉');
    expect(closed, 0);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('同一帧画完后先打开另一页、再关这一页：那一页不丢，这一页等它关掉再关', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();

    // 一键导入也在帧画完后打开页，排在关页前面：关页时路由表里已经有它，导航还没重建
    WidgetsBinding.instance.addPostFrameCallback((_) => router.push('/later'));
    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    expect(find.text('later'), findsOneWidget, reason: '后打开的那一页不能被连带删掉');
    expect(closed, 0);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('要求关页以后、真正关掉之前，closingOwnRoute 为 true（页面据此不再接受第二次保存）', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();

    final own = key.currentState!;
    expect(own.closingOwnRoute, isFalse);
    own.closeOwnRouteWhenShown();
    expect(own.closingOwnRoute, isTrue, reason: '这一帧画完之前');
    await tester.pumpAndSettle();
    expect(own.closingOwnRoute, isTrue, reason: '盖着另一页，等它关掉');

    router.pop();
    await tester.pump();
    expect(own.closingOwnRoute, isTrue, reason: '回到最上面、下一帧才关');
  });

  testWidgets('等着的那一页还没画出来就被移除了：这一页不一直等，下一帧照常关', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();

    final before = router.routerDelegate.currentConfiguration;
    var closed = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => router.push('/later'));
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 后打开的页在导航重建之前就从路由表里去掉：这一页始终在最上面，「回到最上面」不会发生
      expect(closed, 0, reason: '关页时路由表里已经有后打开的页');
      router.restore(before);
    });
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('连着两帧都有页打开、又在导航重建之前被移除：这一页不一直等，照常关', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();

    final before = router.routerDelegate.currentConfiguration;
    final binding = WidgetsBinding.instance;
    var closed = 0;
    binding.addPostFrameCallback((_) {
      router.push('/later');
      binding.addPostFrameCallback((_) => router.push('/later'));
    });
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    binding.addPostFrameCallback((_) {
      router.restore(before);
      binding.addPostFrameCallback((_) => router.restore(before));
    });
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('这一页开着对话框、上面又盖着另一页：那一页关掉后对话框留着，用户关掉对话框才关这一页', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    showDialog<void>(context: key.currentContext!, builder: (_) => const AlertDialog(content: Text('own dialog')));
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();

    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('own dialog'), findsOneWidget, reason: '用户还没看到的对话框不替他关掉');
    expect(closed, 0);

    Navigator.of(tester.element(find.text('own dialog'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('等着关的这一页回到最上面后，同一帧里又弹出对话框：关页不连带关掉这个对话框', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();

    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    router.pop();
    // 盖着的页关掉以后的第一帧画完时，别处弹出一个对话框（例如启动后的更新检查）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog<void>(
        context: router.routerDelegate.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(content: Text('late dialog')),
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('late dialog'), findsOneWidget, reason: '用户还没看到的对话框不替他关掉');
    expect(closed, 1, reason: '关页在对话框弹出之前，同一个回调里看到这一页在最上面就关了');

    Navigator.of(tester.element(find.text('late dialog'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });

  testWidgets('盖着的页关掉后、关页之前先弹出对话框：这一页接着等，用户关掉对话框才关', (tester) async {
    final key = GlobalKey<_OwnPageState>();
    final router = buildRouter(_OwnPage(key: key));
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/own');
    await tester.pumpAndSettle();
    router.push('/later');
    await tester.pumpAndSettle();

    var closed = 0;
    key.currentState!.closeOwnRouteWhenShown(onClosed: () => closed++);
    await tester.pumpAndSettle();
    // 对话框的帧尾回调排在关页重试之前
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog<void>(
        context: router.routerDelegate.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(content: Text('late dialog')),
      );
    });
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('late dialog'), findsOneWidget, reason: '用户还没看到的对话框不替他关掉');
    expect(closed, 0);
    expect(ModalRoute.of(key.currentContext!)!.isActive, isTrue);

    Navigator.of(tester.element(find.text('late dialog'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('base'), findsOneWidget);
    expect(closed, 1);
  });
}

class _OwnPage extends StatefulWidget {
  const _OwnPage({super.key});

  @override
  State<_OwnPage> createState() => _OwnPageState();
}

class _OwnPageState extends State<_OwnPage> with CloseOwnRouteWhenShown<_OwnPage> {
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('own'));
}

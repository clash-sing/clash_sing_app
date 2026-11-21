import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 表单用声明的方式（页面列表里加一页、去掉一页）打开和撤掉：导航器是在构建期里处理这些页面的，
/// 「开着几块对话框」的数这时候变，导航器外面跟着它重画的部件（窗口顶上那一条）不能因此报错。
class _Pages extends StatefulWidget {
  const _Pages({super.key});

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  int forms = 0;

  void show(int count) => setState(() => forms = count);

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [
      const MaterialPage<void>(child: Scaffold(body: Center(child: Text('后面的页面')))),
      for (var i = 0; i < forms; i++)
        DesktopDialogPage<void>(key: ValueKey('form-$i'), child: Scaffold(body: Center(child: Text('表单 $i')))),
    ],
    onDidRemovePage: (_) {},
  );
}

void main() {
  final pages = GlobalKey<_PagesState>();

  /// 导航器旁边有一个跟着这个数重画的部件：和窗口顶上那一条的位置一样，不在导航器里面。
  Widget app() => MaterialApp(
    theme: lightTheme,
    home: Column(
      children: [
        ValueListenableBuilder<int>(
          valueListenable: DesktopDialogRoute.open,
          builder: (context, open, _) => Text('open:$open'),
        ),
        Expanded(child: _Pages(key: pages)),
      ],
    ),
  );

  testWidgets('页面列表里加一块表单、再去掉：不报错，数先是 1、再回到 0，旁边的部件跟着变', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(app());
      expect(DesktopDialogRoute.open.value, 0);
      pages.currentState!.show(1);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '构建期里打开表单不应产生框架异常');
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 1);
      expect(find.text('open:1'), findsOneWidget);
      expect(find.text('表单 0'), findsOneWidget);
      pages.currentState!.show(0);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '构建期里撤掉表单不应产生框架异常');
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 0);
      expect(find.text('open:0'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('一次加两块、一次全去掉：数是 2，再回到 0', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(app());
      pages.currentState!.show(2);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(DesktopDialogRoute.open.value, 2);
      pages.currentState!.show(0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(DesktopDialogRoute.open.value, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('表单还开着整棵树就换掉：数也还回去', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(app());
      pages.currentState!.show(1);
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(DesktopDialogRoute.open.value, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

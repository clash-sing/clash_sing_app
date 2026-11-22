import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上，表单对话框对读屏是一条有名字的路由：给了名字，打开时读出来。
void main() {
  Widget app({String Function(BuildContext context)? label}) => MaterialApp(
    theme: lightTheme,
    home: Navigator(
      pages: [
        const MaterialPage<void>(child: Scaffold(body: Text('后面的页面'))),
        DesktopDialogPage<void>(label: label, child: const Scaffold(body: Text('表单'))),
      ],
      onDidRemovePage: (_) {},
    ),
  );

  /// 包着表单的那一层语义范围。
  SemanticsNode scopeOf(WidgetTester tester) => find.semantics
      .ancestor(of: find.semantics.byLabel('表单'), matching: find.semantics.byPredicate((n) => n.flagsCollection.scopesRoute))
      .evaluate()
      .first;

  testWidgets('给了名字：语义范围带路由名称，名字就是给的那一句', (tester) async {
    final handle = tester.ensureSemantics();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(app(label: (context) => '添加订阅'));
      await tester.pumpAndSettle();
      final scope = scopeOf(tester);
      expect(scope.flagsCollection.namesRoute, isTrue);
      expect(scope.label, '添加订阅');
    } finally {
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    }
  });

  testWidgets('没给名字：只是一个语义范围，没有路由名称', (tester) async {
    final handle = tester.ensureSemantics();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final scope = scopeOf(tester);
      expect(scope.flagsCollection.namesRoute, isFalse);
      expect(scope.label, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    }
  });

  testWidgets('触控的平台：整页，给的名字用不上', (tester) async {
    final handle = tester.ensureSemantics();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(app(label: (context) => '添加订阅'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('desktop-dialog-panel')), findsNothing);
      expect(find.semantics.byPredicate((n) => n.label == '添加订阅').evaluate(), isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    }
  });
}

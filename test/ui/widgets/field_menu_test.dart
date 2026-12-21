import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框里的右键菜单：鼠标操作的平台上和应用里别的右键菜单是一个样子；手机上是系统的那一种。
void main() {
  Future<void> open(WidgetTester tester) async {
    final controller = TextEditingController(text: 'node-a');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: SearchBox(controller: controller, hint: '搜索', onChanged: (_) {}),
        ),
      ),
    );
    final field = tester.getRect(find.byType(EditableText));
    await tester.tapAt(
      field.centerLeft + const Offset(20, 0),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
  }

  const menu = ValueKey('text-menu');

  testWidgets('桌面', (tester) async {
    await open(tester);
    expect(find.byKey(menu), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('手机', (tester) async {
    await open(tester);
    expect(find.byKey(menu), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

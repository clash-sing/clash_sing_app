import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:flutter/foundation.dart';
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
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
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

  testWidgets('选中的文字复制走：macOS 上写「拷贝」，和菜单栏「编辑」里一样；Windows 写「复制」', (tester) async {
    await open(tester);
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    // Mac 上点右键就选中了那个词；Windows 上先全选，再点一次右键
    if (!mac) {
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byType(EditableText));
      await tester.tapAt(field.centerLeft + const Offset(20, 0), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }
    expect(find.text('拷贝'), mac ? findsOneWidget : findsNothing);
    expect(find.text('复制'), mac ? findsNothing : findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('手机', (tester) async {
    await open(tester);
    expect(find.byKey(menu), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

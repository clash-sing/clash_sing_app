import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上，对话框的四边都留 24，标题 20 号；标题、说明的左边和键的右边各在一条线上。
void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  final panel = find.byKey(const ValueKey('sample-panel'));

  Future<void> open(WidgetTester tester, {bool canConfirm = true}) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false),
      home: Scaffold(
        body: DesktopPanel(
          name: 'sample',
          title: '标题',
          message: '说明',
          actions: [
            DesktopPanelButton(label: '取消', onTap: () {}),
            DesktopPanelButton(label: '安装', primary: true, onTap: canConfirm ? () {} : null),
          ],
        ),
      ),
    ),
  );

  testWidgets('标题、说明从 24 起，键到右边 24、下边 24；标题 20 号', (tester) async {
    await open(tester);
    final box = tester.getRect(panel);
    final title = tester.getRect(find.text('标题'));
    expect(title.left, box.left + 24);
    expect(title.top, box.top + 24);
    expect(tester.renderObject<RenderParagraph>(find.text('标题')).text.style!.fontSize, 20);
    expect(tester.getRect(find.text('说明')).left, box.left + 24);
    final ok = tester.getRect(find.widgetWithText(DesktopPanelButton, '安装'));
    final cancel = tester.getRect(find.widgetWithText(DesktopPanelButton, '取消'));
    final last = ok.right > cancel.right ? ok : cancel;
    expect(last.right, box.right - 24);
    expect(last.bottom, box.bottom - 24);
  }, variant: desktop);

  testWidgets('不能点的键：底比「取消」淡，字是次要色', (tester) async {
    await open(tester, canConfirm: false);
    final tone = AppTone.of(tester.element(panel));
    Color fillOf(String label) => tester
        .widgetList<Container>(
          find.descendant(of: find.widgetWithText(DesktopPanelButton, label), matching: find.byType(Container)),
        )
        .map((c) => c.decoration)
        .whereType<ShapeDecoration>()
        .first
        .color!;
    expect(fillOf('安装'), DesktopLook.disabledFill(tone));
    expect(fillOf('取消'), DesktopLook.fill(tone));
    expect(tester.renderObject<RenderParagraph>(find.text('安装')).text.style!.color, tone.mut);
  }, variant: desktop);

  testWidgets('放选项的面板：内容上面留 24', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPanelSheet<void>(context, builder: (_) => const SizedBox(height: 120, child: Text('内容'))),
              child: const Text('开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('开'));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byKey(const ValueKey('panel-dialog')));
    expect(tester.getRect(find.text('内容')).top, box.top + 24);
  }, variant: desktop);
}

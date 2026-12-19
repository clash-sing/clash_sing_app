import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

void main() {
  late ShellRig rig;
  setUp(() => rig = ShellRig());
  tearDown(() => rig.dispose());

  final page = find.byKey(pageBodyKey);
  ClipRRect sheetOf(WidgetTester tester) =>
      tester.widget<ClipRRect>(find.ancestor(of: page, matching: find.byType(ClipRRect)).last);

  testWidgets('内容面贴住窗口的右边和下边，只有靠侧栏的上角是圆的', (tester) async {
    await rig.pump(tester, width: 1000);
    final sheet = tester.getRect(find.byWidget(sheetOf(tester)));
    expect(sheet.right, 1000);
    expect(sheet.bottom, 700);
    expect(sheet.left, DesktopSidebar.width);

    final radius = sheetOf(tester).borderRadius.resolve(TextDirection.ltr);
    expect(radius.topLeft.x, greaterThan(0));
    expect([radius.topRight, radius.bottomLeft, radius.bottomRight], everyElement(Radius.zero));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
}

import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Mac 的系统设置「显示滚动条」在应用开着时变了（改设置、插拔鼠标）：已经在屏幕上的列表不用先滚一下就跟着变。
void main() {
  testWidgets('一页开着不动，系统改成始终显示又改回来：滚动条出现、再消失', (tester) async {
    addTearDown(() => macScrollbarsAlwaysShown.value = false);
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        theme: appTheme(Brightness.light, connected: false),
        home: ListView(children: const [SizedBox(height: 3000)]),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final bar = find.byWidgetPredicate((w) => w is RawScrollbar);
    final thumb = ScrollbarTheme.of(tester.element(find.byType(ListView))).thumbColor!.resolve({})!;
    final drawn = paints
      ..something((m, args) => m == #drawRRect && isSameColorAs(thumb).matches((args[1] as Paint).color, {}));
    await settle();
    expect(bar, isNot(drawn));
    macScrollbarsAlwaysShown.value = true;
    await settle();
    expect(bar, drawn);
    macScrollbarsAlwaysShown.value = false;
    await settle();
    expect(bar, isNot(drawn));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

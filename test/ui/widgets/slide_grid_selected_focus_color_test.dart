import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 一组格子里选中的那一块拿到键盘焦点时的焦点框：选中的底不是深蓝（侧栏画在窗口外框上，
/// 给了选中块上的字色）时用那个字色，看得见；没给的照旧用深蓝上的反白。
void main() {
  Future<void> pump(WidgetTester tester, Widget body, {ThemeData? theme}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: body),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Widget sidebar() => Row(
    children: [
      DesktopSidebar(
        index: 0,
        onDestination: (_) {},
        phase: ConnectionPhase.idle,
        hasSubscription: true,
        onPower: () {},
      ),
      const Expanded(child: SizedBox()),
    ],
  );

  final selectedItem = find.byKey(const ValueKey('slide-grid-item-0'));

  /// 用 Tab 把焦点移到选中的那一块，返回它的焦点框颜色。
  Future<Color?> focusRingOfSelected(WidgetTester tester) async {
    bool onSelected() {
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus == null) return false;
      return find.descendant(of: selectedItem, matching: find.byWidget(focus.widget)).evaluate().contains(focus);
    }

    for (var i = 0; i < 20 && !onSelected(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onSelected(), isTrue, reason: 'Tab 应当能把焦点移到选中的那一块（测试的前提）');
    await tester.pump(const Duration(milliseconds: 300));
    final ring = tester
        .widgetList<DecoratedBox>(find.descendant(of: selectedItem, matching: find.byType(DecoratedBox)))
        .map((b) => b.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.border != null)
        .toList();
    expect(ring, isNotEmpty, reason: '选中的那一块拿到焦点后应当画焦点框');
    return (ring.first.border! as Border).top.color;
  }

  testWidgets('浅色主题的侧栏：选中项拿到焦点，焦点框是深蓝，不是和底一样的白', (tester) async {
    await pump(tester, sidebar());
    final tone = AppTone.of(tester.element(find.byType(SlideGrid)));
    final color = await focusRingOfSelected(tester);
    expect(color, tone.sel, reason: '侧栏选中项的焦点框应当用选中块上的字色（深蓝），不是白色');
    expect(color, isNot(tone.onSel));
    expect(color, isNot(DesktopTone.resolve(Brightness.light, connected: false).slab));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('深色主题的侧栏：选中项的焦点框和选中的底分得开', (tester) async {
    await pump(tester, sidebar(), theme: darkTheme);
    final tone = AppTone.of(tester.element(find.byType(SlideGrid)));
    final color = await focusRingOfSelected(tester);
    expect(color, tone.sel);
    expect(color, isNot(DesktopTone.resolve(Brightness.dark, connected: false).slab));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('没给选中块字色的一组（手机、平板、电视上的）：选中项的焦点框照旧是反白', (tester) async {
    await pump(
      tester,
      Column(
        children: [
          SizedBox(
            width: 300,
            child: SlideGrid(
              count: 3,
              selected: 0,
              onSelect: (_) {},
              itemBuilder: (context, i, on) => Center(child: Text('node-$i')),
            ),
          ),
        ],
      ),
    );
    final tone = AppTone.of(tester.element(find.byType(SlideGrid)));
    expect(await focusRingOfSelected(tester), tone.onSel);
  }, variant: TargetPlatformVariant.all());
}

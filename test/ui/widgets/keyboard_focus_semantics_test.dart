import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面的读屏跟着键盘焦点走：带读屏名称的控件要报「能聚焦」「焦点在这里」，读屏也能把焦点放过来。
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false),
      locale: const Locale('zh'),
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  Matcher button(String label, {required bool focused, bool toggle = false}) => matchesSemantics(
    label: label,
    isButton: true,
    hasEnabledState: true,
    isEnabled: true,
    hasTapAction: true,
    hasToggledState: toggle,
    isFocusable: true,
    isFocused: focused,
    hasFocusAction: true,
  );

  /// [first]、[second] 是两个控件的读屏名称。焦点依次放到两个上，看读屏的焦点标志跟不跟着走。
  Future<void> check(WidgetTester tester, String first, String second, {bool toggle = false}) async {
    SemanticsNode node(String label) => tester.getSemantics(find.bySemanticsLabel(label));
    await tester.pump();
    expect(node(first), button(first, focused: false, toggle: toggle));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(node(first), button(first, focused: true, toggle: toggle));
    expect(node(second), button(second, focused: false));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(node(first), button(first, focused: false, toggle: toggle));
    expect(node(second), button(second, focused: true));
    // 读屏把焦点放回第一个：键盘焦点跟着过去
    tester.semantics.performAction(find.semantics.byLabel(first), SemanticsAction.focus);
    await tester.pumpAndSettle();
    expect(node(first), button(first, focused: true, toggle: toggle));
  }

  Widget press(String label) => Pressable(semanticLabel: label, onTap: () {}, child: Text('$label 的字'));

  testWidgets('可点的块', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, Column(children: [press('甲'), press('乙')]));
    await check(tester, '甲', '乙');
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('焦点标志说的是焦点在不在，不看画不画焦点框：正在用鼠标时也报', (tester) async {
    final handle = tester.ensureSemantics();
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await pump(tester, Pressable(semanticLabel: '甲', focusNode: focus, onTap: () {}, child: const Text('x')));
    focus.requestFocus();
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('甲')), button('甲', focused: true));
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('不能点的块不报能聚焦', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, const Pressable(semanticLabel: '甲', child: Text('x')));
    expect(
      tester.getSemantics(find.bySemanticsLabel('甲')),
      matchesSemantics(label: '甲', isButton: true, hasEnabledState: true),
    );
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('侧栏的连接开关', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      Column(children: [ConnectSwitch(phase: ConnectionPhase.idle, onTap: () {}), press('乙')]),
    );
    await check(tester, S.of(tester.element(find.byType(ConnectSwitch))).actionConnect, '乙', toggle: true);
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('一页中间的大按钮', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      Column(
        children: [
          IdleActionButton(label: '取消', spokenLabel: '取消连接', onTap: () {}),
          IdleActionButton(label: '看日志', onTap: () {}),
        ],
      ),
    );
    await check(tester, '取消连接', '看日志');
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('安卓上读屏拿到的和原来一样：节点有焦点标志时 TalkBack 的光标会跟着键盘焦点跳，这里不加', (tester) async {
    final handle = tester.ensureSemantics();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await pump(
      tester,
      Pressable(semanticLabel: '甲', tapHint: '打开', focusNode: focus, onTap: () {}, child: const Text('x')),
    );
    final plain = matchesSemantics(
      label: '甲',
      isButton: true,
      hasEnabledState: true,
      isEnabled: true,
      hasTapAction: true,
      onTapHint: '打开',
    );
    expect(tester.getSemantics(find.bySemanticsLabel('甲')), plain);
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    expect(tester.getSemantics(find.bySemanticsLabel('甲')), plain);
    handle.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

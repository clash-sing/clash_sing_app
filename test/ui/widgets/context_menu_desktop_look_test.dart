import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上菜单的样子和位置。
void main() {
  final desktop = const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  const anchorKey = ValueKey('anchor');

  Future<void> open(
    WidgetTester tester,
    List<ContextMenuItem> items, {
    Offset at = const Offset(500, 100),
    double width = 200,
    Brightness brightness = Brightness.light,
    Size window = const Size(860, 400),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(brightness, connected: false),
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: at.dx,
                top: at.dy,
                width: width,
                height: 36,
                child: Builder(
                  builder: (context) => TextButton(
                    key: anchorKey,
                    onPressed: () => showMenuBelow(context, items, field: true),
                    child: const Text('x'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(anchorKey));
    await tester.pumpAndSettle();
  }

  Rect menuRect(WidgetTester tester, String item) => tester.getRect(
    find.ancestor(of: find.text(item), matching: find.byWidgetPredicate((w) => w is Material && w.elevation == 2)).first,
  );

  List<ContextMenuItem> many(int n, {VoidCallback? last, int? checked}) => [
    for (var i = 0; i < n; i++)
      ContextMenuItem(
        label: 'item-$i',
        checked: checked == null ? null : i == checked,
        onSelected: i == n - 1 ? (last ?? () {}) : () {},
      ),
  ];

  testWidgets('下拉框的菜单：框下 4 开始，左边对齐，不比框窄；框靠右也一样', (tester) async {
    await open(tester, many(3));
    final box = tester.getRect(find.byKey(anchorKey)), menu = menuRect(tester, 'item-0');
    expect(menu.top, box.bottom + 4);
    expect(menu.left, box.left);
    expect(menu.width, greaterThanOrEqualTo(box.width));
  }, variant: desktop);

  testWidgets('下拉框很宽：菜单跟着宽，不停在框架默认的最大宽度', (tester) async {
    await open(tester, many(3), at: const Offset(20, 100), width: 420);
    expect(menuRect(tester, 'item-0').width, 420);
  }, variant: desktop);

  testWidgets('项很多、下面放不下：菜单不往上移、不盖住下拉框，自己滚动，最后一项选得到', (tester) async {
    var picked = false;
    await open(tester, many(30, last: () => picked = true));
    final box = tester.getRect(find.byKey(anchorKey)), menu = menuRect(tester, 'item-0');
    expect(menu.top, box.bottom + 4);
    expect(menu.bottom, lessThanOrEqualTo(400 - 8));
    await tester.scrollUntilVisible(find.text('item-29'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('item-29'));
    await tester.pumpAndSettle();
    expect(picked, isTrue);
  }, variant: desktop);

  testWidgets('菜单里的字平时是常规字重，选中的那一项是粗体', (tester) async {
    await open(tester, many(3, checked: 1));
    FontWeight? weight(String t) => tester.widget<Text>(find.text(t)).style?.fontWeight;
    expect([weight('item-0'), weight('item-1'), weight('item-2')], [FontWeight.w400, FontWeight.w700, FontWeight.w400]);
  }, variant: desktop);

  testWidgets('深色：菜单的底比页面亮一档', (tester) async {
    await open(tester, many(2), brightness: Brightness.dark);
    final color = tester
        .widget<Material>(
          find
              .ancestor(of: find.text('item-0'), matching: find.byWidgetPredicate((w) => w is Material && w.elevation == 2))
              .first,
        )
        .color!;
    final tone = AppTone.resolve(Brightness.dark, connected: false, desktop: true);
    expect(color.computeLuminance(), greaterThan(DesktopLook.sheet(tone, Brightness.dark).computeLuminance()));
  }, variant: desktop);

  testWidgets('从右键菜单里点「删除」：确认框的焦点在「取消」，按回车不会删', (tester) async {
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => ContextMenuRegion(
                items: [
                  ContextMenuItem(
                    label: '删除订阅',
                    destructive: true,
                    onSelected: () => showConfirmSheet(
                      context,
                      title: '删除「示例订阅」？',
                      confirmLabel: '删除',
                      destructive: true,
                    ).then((ok) => answer = ok),
                  ),
                ],
                child: TextButton(autofocus: true, onPressed: () {}, child: const Text('row')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('row'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除订阅'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  }, variant: desktop);
}

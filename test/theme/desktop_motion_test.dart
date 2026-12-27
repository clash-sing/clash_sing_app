import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/main_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/morph_switch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上，点一下很快就要看到结果：过渡比手机短。手机的时长不变。
void main() {
  T on<T>(TargetPlatform platform, T Function() read) {
    debugDefaultTargetPlatformOverride = platform;
    try {
      return read();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  test('手机的时长不变', () {
    final ms = on(TargetPlatform.android, () => [
      for (final d in [
        Motion.press, Motion.fade, Motion.page, Motion.select, Motion.tone, Motion.washIn, Motion.washOut,
        Motion.halo, Motion.unfold, Motion.fold, Motion.open, Motion.close,
      ])
        d.inMilliseconds,
    ]);
    expect(ms, [120, 200, 160, 320, 400, 620, 320, 220, 420, 320, 340, 280]);
  });

  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS]) {
    test('${platform.name}：平常的过渡不超过 200 毫秒，连上时铺满窗口不超过 320 毫秒，收起不比展开慢', () {
      on(platform, () {
        for (final d in [
          Motion.press, Motion.fade, Motion.page, Motion.select, Motion.tone, Motion.washOut,
          Motion.halo, Motion.unfold, Motion.fold, Motion.open, Motion.close,
        ]) {
          expect(d.inMilliseconds, inInclusiveRange(80, 200));
        }
        expect(Motion.washIn.inMilliseconds, inInclusiveRange(240, 320));
        expect(Motion.washOut, lessThanOrEqualTo(Motion.washIn));
        expect(Motion.fold, lessThanOrEqualTo(Motion.unfold));
        expect(Motion.close, lessThanOrEqualTo(Motion.open));
      });
    });
  }

  /// 点一下按钮，过两帧以后菜单有多高；再看它最后有多高。
  Future<(double, double)> menuHeights(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMenuBelow(context, [
                for (final name in ['a', 'b', 'c', 'd']) ContextMenuItem(label: name, onSelected: () {}),
              ]),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    double height() {
      final surface = find.ancestor(of: find.text('a'), matching: find.byType(Material)).first;
      return tester.getSize(surface).height;
    }

    final first = height();
    await tester.pumpAndSettle();
    return (first, height());
  }

  testWidgets('Windows：点开菜单，下一帧就是完整的菜单，不慢慢展开', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final (first, last) = await menuHeights(tester);
    debugDefaultTargetPlatformOverride = null;
    expect(first, last);
  });

  testWidgets('Android：菜单照框架的样子展开', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final (first, last) = await menuHeights(tester);
    debugDefaultTargetPlatformOverride = null;
    expect(first, lessThan(last));
  });

  testWidgets('Windows：换页时第一帧就看得到新页面，100 毫秒以后完全显示', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    Widget page(int index) => Directionality(
      textDirection: TextDirection.ltr,
      child: TabFade(index: index, child: Text('$index')),
    );
    await tester.pumpWidget(page(0));
    await tester.pumpWidget(page(1));
    double opacity() => tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value;
    final first = opacity();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final last = opacity();
    debugDefaultTargetPlatformOverride = null;
    expect(first, greaterThan(0), reason: '第一帧不能是空白');
    expect(last, 1);
  });

  testWidgets('Android：换页从看不见开始淡入，160 毫秒走完', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Widget page(int index) => Directionality(
      textDirection: TextDirection.ltr,
      child: TabFade(index: index, child: Text('$index')),
    );
    await tester.pumpWidget(page(0));
    await tester.pumpWidget(page(1));
    double opacity() => tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value;
    final first = opacity();
    await tester.pump(const Duration(milliseconds: 80));
    final middle = opacity();
    await tester.pump(const Duration(milliseconds: 80));
    final last = opacity();
    debugDefaultTargetPlatformOverride = null;
    expect(first, 0);
    expect(middle, closeTo(0.5, 0.01));
    expect(last, 1);
  });

  testWidgets('Windows：小对话框和二级页面的对话框用同样的时长', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      ),
    );
    showDesktopDialog<void>(page, builder: (_) => const DesktopPanel(name: 'x', title: 'title'));
    await tester.pump();
    final route = ModalRoute.of(tester.element(find.text('title')))!;
    final (enter, exit, want) = (route.transitionDuration, route.reverseTransitionDuration, Motion.fade);
    Navigator.of(tester.element(find.text('title'))).pop();
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
    expect(enter, want);
    expect(exit, want);
    expect(DesktopDialogRoute.open.value, 0);
  });

  testWidgets('Windows：换版式时连着卡住两帧，旧的还没淡完，不会直接跳过去', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    Widget page(int key) => MaterialApp(home: MorphSwitch(stateKey: key, child: Text('$key')));
    await tester.pumpWidget(page(0));
    await tester.pumpWidget(page(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    final old = tester
        .widget<FadeTransition>(find.ancestor(of: find.text('0'), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
    expect(old, greaterThan(0));
  });
}

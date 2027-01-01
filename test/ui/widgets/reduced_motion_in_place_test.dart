import 'dart:async';

import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../home/desktop_home_rig.dart';

/// 系统关了动画：这些地方换样子时直接到位，下一帧就是最后的样子，没有过渡。
void main() {
  Widget still(Widget app) => Builder(
    builder: (context) => MediaQuery(
      data: MediaQueryData.fromView(View.of(context)).copyWith(disableAnimations: true),
      child: app,
    ),
  );

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    still(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  /// 只画一帧，记下 [look]；再等一秒，看有没有接着变。
  Future<void> expectInPlace(WidgetTester tester, Object? Function() look, {required Object? before}) async {
    await tester.pump();
    final first = look();
    expect(first, isNot(before), reason: '这一下应该变了样子');
    await tester.pump(const Duration(seconds: 1));
    expect(look(), first);
  }

  /// [inside] 外面那几层透明度合起来是多少。
  double opacityOver(WidgetTester tester, Finder inside) => tester
      .widgetList<FadeTransition>(find.ancestor(of: inside, matching: find.byType(FadeTransition)))
      .fold(1, (v, w) => v * w.opacity.value);

  final platforms = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android});
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('开关', (tester) async {
    await pump(tester, const CsSwitch(value: false));
    Object look() => (
      tester.getRect(find.byKey(const ValueKey('cs-switch-thumb'))),
      tester
          .widgetList<Container>(find.descendant(of: find.byType(CsSwitch), matching: find.byType(Container)))
          .map((c) => c.decoration)
          .toList()
          .toString(),
    );
    final before = look();
    await pump(tester, const CsSwitch(value: true));
    await expectInPlace(tester, look, before: before);
  }, variant: platforms);

  testWidgets('一排几项换选中：字的颜色', (tester) async {
    Widget strip(int selected) => SlideStrip(
      count: 2,
      selected: selected,
      onSelect: (_) {},
      itemBuilder: (context, i, sel) => Text('项$i'),
    );
    await pump(tester, strip(0));
    await tester.pumpAndSettle();
    Object? look() => tester.renderObject<RenderParagraph>(find.text('项1')).text.style?.color;
    final before = look();
    await pump(tester, strip(1));
    await expectInPlace(tester, look, before: before);
  }, variant: platforms);

  testWidgets('测速时延迟变淡', (tester) async {
    addTearDown(() => latencyTesting.value = false);
    await pump(tester, const LatencyText(delay: 87, tested: true));
    Object look() => opacityOver(tester, find.textContaining('87', findRichText: true).first);
    final before = look();
    latencyTesting.value = true;
    await expectInPlace(tester, look, before: before);
  }, variant: platforms);

  testWidgets('窗口不在前台时右上角的按钮变淡', (tester) async {
    await pump(tester, const WindowCaptionBar(child: Text('内容')));
    Object look() => opacityOver(tester, find.byType(WindowCaptionButton).first);
    final before = look();
    (tester.state(find.byType(WindowCaptionBar)) as DesktopWindowListener).onWindowBlur();
    await expectInPlace(tester, look, before: before);
  }, variant: windows);

  testWidgets('开着对话框时窗口顶上那一条压暗', (tester) async {
    addTearDown(() => DesktopDialogRoute.open.value = 0);
    await pump(tester, const WindowCaptionBar(child: Text('内容')));
    Object? look() {
      final strip = find.ancestor(
        of: find.byKey(const ValueKey('window-caption')),
        matching: find.byWidgetPredicate((w) => w is DecoratedBox && w.position == DecorationPosition.foreground),
      );
      return (tester.widget<DecoratedBox>(strip.first).decoration as BoxDecoration).color;
    }

    final before = look();
    DesktopDialogRoute.open.value = 1;
    await expectInPlace(tester, look, before: before);
  }, variant: windows);

  testWidgets('主页重新取出口 IP 时地址变淡', (tester) async {
    SettingsStorage.mockInit();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    var hold = false;
    final pending = Completer<IpModel?>();
    final ip = IpModel(ip: '203.0.113.7', version: IpVersion.ipv4, countryCode: 'TH');
    final rig = DesktopHomeRig(ipLoader: () => hold ? pending.future : Future.value(ip));
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState());
    await tester.pumpWidget(still(rig.page()));
    await tester.pumpAndSettle();
    Object look() => opacityOver(tester, find.textContaining('203.0.113.7', findRichText: true).first);
    final before = look();
    hold = true;
    unawaited(rig.connect.refresh());
    await tester.pump();
    await expectInPlace(tester, look, before: before);
    pending.complete(ip);
    await tester.pump(const Duration(seconds: 1));
  }, variant: windows);
}

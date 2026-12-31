import 'dart:ui' as ui;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../ui/main/shell_rig.dart';

/// 最大化着的窗口：中间的按钮是还原。
class _MaximizedWindow extends Fake implements DesktopWindowAdapter {
  @override
  bool get isMaximized => true;
  @override
  void attach(DesktopWindowEventCallback onEvent) {}
  @override
  void detach() {}
}

/// 连上、断开的过渡里，画在窗口外框上的字和按钮跟着深蓝的前沿换颜色：前沿到了哪里，哪里才变白。
void main() {
  late ShellRig rig;
  setUp(() => rig = ShellRig());
  tearDown(() => rig.dispose());

  const size = Size(1000, 700);
  const key = ValueKey('window');

  Future<void> pump(WidgetTester tester, {double? width}) => rig.pump(
    tester,
    width: width ?? size.width,
    // 和 main.dart 一样：主题跟着连接状态渐变
    builder: (context, child) => AnimatedTheme(
      data: appTheme(
        Brightness.light,
        connected: context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted),
      ),
      duration: Motion.tone,
      child: RepaintBoundary(key: key, child: WindowWash(child: WindowCaptionBar(child: child!))),
    ),
  );

  Future<Color Function(Offset)> paint(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final data = await tester.runAsync(() async => (await boundary.toImage()).toByteData(format: ui.ImageByteFormat.rawRgba));
    return (at) {
      final i = (at.dy.toInt() * boundary.size.width.toInt() + at.dx.toInt()) * 4;
      return Color.fromARGB(255, data!.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
    };
  }

  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
  }

  /// 走 [count] 帧，数出标题栏的三个按钮、导航项的字、开关左边的状态词各有几帧看不清。
  Future<Map<String, int>> unreadable(WidgetTester tester, int count) async {
    final bad = {'最小化': 0, '最大化': 0, '关闭': 0, '主页': 0, '订阅': 0, '日志': 0, '状态词': 0};
    for (var i = 0; i < count; i++) {
      final color = await paint(tester);
      void check(String name, Color ink, Offset ground) {
        if (contrast(ink, color(ground)) < 3) bad[name] = bad[name]! + 1;
      }

      for (final (at, name) in ['最小化', '最大化', '关闭'].indexed) {
        final button = find.byType(WindowCaptionButton).at(at);
        final brightness = tester.widget<WindowCaptionButton>(button).brightness;
        check(name, brightness == Brightness.dark ? Colors.white : Colors.black, tester.getRect(button).topLeft + const Offset(4, 4));
      }
      for (final name in ['主页', '订阅', '日志']) {
        final text = find.text(name).first;
        final ink = tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText))).text.style!.color!;
        check(name, ink, tester.getRect(text).centerRight + const Offset(-1, 0) + const Offset(0, 0) + Offset(200 - tester.getRect(text).right, 0));
      }
      // 状态词和开关排在同一行，在它左边；底色取字上面一点的地方
      final toggle = tester.getRect(find.byType(ConnectSwitch));
      final word = find.byElementPredicate((e) {
        final box = e.renderObject;
        if (e.widget is! RichText || box is! RenderParagraph || !box.hasSize) return false;
        final at = box.localToGlobal(box.size.center(Offset.zero));
        return at.dx < toggle.left && (at.dy - toggle.center.dy).abs() < 10;
      }).last;
      check(
        '状态词',
        tester.renderObject<RenderParagraph>(word).text.style!.color!,
        tester.getRect(word).topCenter - const Offset(0, 3),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    return bad;
  }

  /// 走 [count] 帧，数出连接开关的轨道、键盘焦点框的颜色各有几帧和开关身后的底色分不开。
  /// 轨道按它要变成的颜色算，不算自己渐变途中的颜色。
  Future<Map<String, int>> switchUnreadable(WidgetTester tester, int count) async {
    final bad = {'轨道': 0, '焦点框': 0};
    for (var i = 0; i < count; i++) {
      final color = await paint(tester);
      final track = find.byKey(const ValueKey('connect-switch-track'));
      // 身后的底色取轨道上边中点再往上 6 的地方
      final ground = color(tester.getRect(track).topCenter - const Offset(0, 6));
      final inks = {
        '轨道': (tester.widget<AnimatedContainer>(track).decoration! as ShapeDecoration).color!,
        '焦点框': AppTone.of(tester.element(find.byType(ConnectSwitch))).sel,
      };
      for (final MapEntry(key: name, value: ink) in inks.entries) {
        if (contrast(ink, ground) < 3) bad[name] = bad[name]! + 1;
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    return bad;
  }

  Future<void> phase(WidgetTester tester, ProxyState state) async {
    rig.vpn.push(VpnState(proxyState: state));
    await tester.pump();
    await tester.pump();
  }

  const desktops = TargetPlatformVariant({TargetPlatform.windows});

  Future<void> onAndOff(WidgetTester tester) async {
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await tester.pump(const Duration(milliseconds: 400));
    await phase(tester, const ProxyStarted());
    final on = await unreadable(tester, 45);
    expect(on.values, everyElement(lessThanOrEqualTo(1)), reason: '连上 $on');
    await phase(tester, const ProxyStopped());
    final off = await unreadable(tester, 24);
    expect(off.values, everyElement(lessThanOrEqualTo(1)), reason: '断开 $off');
  }

  testWidgets(
    '浅色主题连上、断开：窗口的三个按钮、导航的字和状态词，每一处看不清的不超过一帧',
    onAndOff,
    variant: desktops,
  );

  testWidgets('窗口最大化着，浅色主题连上、断开：窗口的三个按钮、导航的字和状态词，每一处看不清的不超过一帧', (tester) async {
    DesktopWindow.instance.debugAdapter = _MaximizedWindow();
    addTearDown(() => DesktopWindow.instance.debugAdapter = null);
    await onAndOff(tester);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '还原'), findsOneWidget);
  }, variant: desktops);

  for (final (name, width) in [('宽侧栏', 1000.0), ('只剩图标的窄侧栏', 600.0)]) {
    testWidgets('浅色主题连上、断开：$name的连接开关和它的焦点框，看不清的不超过三帧', (tester) async {
      await pump(tester, width: width);
      await phase(tester, const ProxyStarting());
      await tester.pump(const Duration(milliseconds: 400));
      await phase(tester, const ProxyStarted());
      final on = await switchUnreadable(tester, 40);
      await phase(tester, const ProxyStopped());
      final off = await switchUnreadable(tester, 40);
      expect([...on.values, ...off.values], everyElement(lessThanOrEqualTo(3)), reason: '开关看不清的帧数：连上 $on，断开 $off');
    }, variant: desktops);
  }

  testWidgets('连上的那一刻界面卡住半秒：深蓝还没铺到的地方，字和按钮不先变白', (tester) async {
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await tester.pump(const Duration(milliseconds: 500));
    final on = await unreadable(tester, 30);
    expect(on.values, everyElement(lessThanOrEqualTo(2)), reason: '$on');
  }, variant: desktops);

  testWidgets('打开窗口时已经连着：按钮和字一开始就是白的', (tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await pump(tester);
    final on = await unreadable(tester, 1);
    expect(on.values, everyElement(0), reason: '$on');
  }, variant: desktops);

  testWidgets('前沿正好经过一行字：同一行的下半截已经是白的，上半截还是深的，整行不会一起看不清', (tester) async {
    await pump(tester);
    final text = tester.getRect(find.text('订阅').first);
    // 测试字体里没有汉字，一个字画成一个空心方框。框线落在哪一列各平台不同：取第一个字里
    // 深色最多的那一列，就是框的竖边，它的两头是方框的上沿和下沿
    final still = await paint(tester);
    var left = text.left;
    var rows = <double>[];
    for (var x = text.left; x < text.left + 14; x++) {
      final dark = [
        for (var y = text.top; y < text.bottom; y++)
          if (still(Offset(x, y)).computeLuminance() < 0.1) y,
      ];
      if (dark.length > rows.length) (left, rows) = (x, dark);
    }
    expect(rows.length, greaterThan(8));
    await phase(tester, const ProxyStarting());
    await tester.pump(const Duration(milliseconds: 400));
    await phase(tester, const ProxyStarted());
    var split = 0;
    for (var i = 0; i < 400 && split == 0; i++) {
      await tester.pump(const Duration(milliseconds: 1));
      final color = await paint(tester);
      double at(double y) => color(Offset(left, y)).computeLuminance();
      if (at(rows.last - 1) > at(rows.first + 1) + 0.3) split++;
    }
    expect(split, greaterThan(0));
  }, variant: desktops);

  testWidgets('正在连接：窗口下边已经是深蓝，状态词和圆点是深底上的颜色；导航仍是浅底上的', (tester) async {
    await pump(tester);
    await phase(tester, const ProxyStarting());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final bad = await unreadable(tester, 3);
    expect(bad.values, everyElement(0), reason: '$bad');
    expect(AppTone.of(tester.element(find.byType(ConnectSwitch))).ink, const Color(0xFFFFFFFF));
    expect(DefaultTextStyle.of(tester.element(find.text('节点').first)).style.color!.computeLuminance(), lessThan(0.2));
  }, variant: desktops);
}

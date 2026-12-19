import 'dart:ui' as ui;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/main/shell_rig.dart';

/// 看画出来的颜色：底色从连接开关铺开，盖到侧栏和窗口的顶条。
void main() {
  late ShellRig rig;
  setUp(() => rig = ShellRig());
  tearDown(() => rig.dispose());

  final off = AppTone.resolve(Brightness.light, connected: false).page;
  final on = AppTone.resolve(Brightness.light, connected: true).page;
  const size = Size(1000, 700);
  const key = ValueKey('window');

  // 连接开关的中心。下面几个点都避开文字和按钮，只露出底色
  final center = Offset(DesktopSidebar.switchCenter.dx, size.height - DesktopSidebar.switchCenter.dy);
  final nearSwitch = center - const Offset(0, 30);
  const sidebarTop = Offset(4, 40);
  const caption = Offset(600, 8);

  Future<void> pump(WidgetTester tester, {bool still = false}) => rig.pump(
    tester,
    width: size.width,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: RepaintBoundary(
        key: key,
        child: WindowWash(child: WindowCaptionBar(child: child!)),
      ),
    ),
  );

  Future<Color Function(Offset)> paint(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final data = await tester.runAsync(() async {
      final image = await boundary.toImage();
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    return (at) {
      final i = (at.dy.toInt() * size.width.toInt() + at.dx.toInt()) * 4;
      return Color.fromARGB(255, data!.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
    };
  }

  Future<void> phase(WidgetTester tester, ProxyState state) async {
    rig.vpn.push(VpnState(proxyState: state));
    await tester.pump();
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester, int count, [int ms = 16]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  const desktops = TargetPlatformVariant({TargetPlatform.windows});

  testWidgets('连上：从开关铺开，先到侧栏下面，最后盖满侧栏和顶条；断开收回开关', (tester) async {
    await pump(tester);
    var color = await paint(tester);
    expect([color(nearSwitch), color(sidebarTop), color(caption)], everyElement(off));

    await phase(tester, const ProxyStarted());
    await frames(tester, 2);
    color = await paint(tester);
    expect(color(nearSwitch), on, reason: '开关旁边先变');
    expect([color(sidebarTop), color(caption)], everyElement(off), reason: '离得远的还没到');

    await frames(tester, 60);
    color = await paint(tester);
    expect([color(nearSwitch), color(sidebarTop), color(caption)], everyElement(on));

    await phase(tester, const ProxyStopping());
    await frames(tester, 8);
    color = await paint(tester);
    expect(color(caption), off, reason: '离得远的先退');
    expect(color(nearSwitch), on);
    await frames(tester, 30);
    color = await paint(tester);
    expect([color(nearSwitch), color(sidebarTop), color(caption)], everyElement(off));
  }, variant: desktops);

  testWidgets('连接中：开关四周先冒出一圈停住，不伸到内容面下面', (tester) async {
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 40);
    final color = await paint(tester);
    expect(color(nearSwitch), on);
    expect(color(center - const Offset(0, 60)), off);
    expect(DesktopSidebar.switchHalo, lessThanOrEqualTo(DesktopSidebar.width - DesktopSidebar.switchCenter.dx));
  }, variant: desktops);

  testWidgets('铺开时卡住半秒：卡住的时间不算，恢复后接着铺，不会直接跳到铺满', (tester) async {
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await tester.pump(const Duration(milliseconds: 500));
    final color = await paint(tester);
    expect(color(caption), off);
  }, variant: desktops);

  testWidgets('系统关了动画：整窗一起渐变，没有圆', (tester) async {
    await pump(tester, still: true);
    await phase(tester, const ProxyStarted());
    await frames(tester, 6);
    var color = await paint(tester);
    expect(color(caption), isNot(off));
    expect(color(caption), color(nearSwitch));
    await frames(tester, 30);
    color = await paint(tester);
    expect([color(nearSwitch), color(sidebarTop), color(caption)], everyElement(on));
  }, variant: desktops);

  testWidgets('打开窗口时已经连着：直接是铺满的底色，不重新铺一遍', (tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await pump(tester);
    final color = await paint(tester);
    expect([color(nearSwitch), color(sidebarTop), color(caption)], everyElement(on));
  }, variant: desktops);
}

import 'dart:ui' as ui;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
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

  const size = Size(1000, 700);
  const key = ValueKey('window');

  // 连接开关的中心。下面几个点都避开文字和按钮，只露出底色
  final center = Offset(DesktopSidebar.switchCenter.dx, size.height - DesktopSidebar.switchCenter.dy);
  final nearSwitch = center - const Offset(0, 30);
  const sidebarTop = Offset(4, 40);
  const sidebarMiddle = Offset(4, 260);
  const caption = Offset(600, 8);

  // 外框是渐变：同一个点没连上、连上各是什么颜色，先各画一遍记下来
  late Color Function(Offset) offAt, onAt;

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

  /// 记下两种外框的颜色；结束时窗口是没连上的。
  Future<void> learn(WidgetTester tester) async {
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await pump(tester);
    onAt = await paint(tester);
    rig.vpn.push(const VpnState());
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    offAt = await paint(tester);
    for (final at in [nearSwitch, sidebarMiddle, sidebarTop, caption]) {
      expect(onAt(at), isNot(offAt(at)));
    }
  }

  final all = [nearSwitch, sidebarTop, caption];

  void same(Color Function(Offset) now, Color Function(Offset) want, List<Offset> points, [String? reason]) {
    for (final at in points) {
      expect(now(at), want(at), reason: '$at ${reason ?? ''}');
    }
  }

  const desktops = TargetPlatformVariant({TargetPlatform.windows});

  testWidgets('连上：从开关铺开，先到侧栏下面，最后盖满侧栏和顶条；断开收回开关', (tester) async {
    await learn(tester);
    await pump(tester);
    var color = await paint(tester);
    same(color, offAt, all);

    await phase(tester, const ProxyStarted());
    await frames(tester, 2);
    color = await paint(tester);
    same(color, onAt, [nearSwitch], '开关旁边先变');
    same(color, offAt, [sidebarTop, caption], '离得远的还没到');

    await frames(tester, 60);
    color = await paint(tester);
    same(color, onAt, all);

    await phase(tester, const ProxyStopping());
    await frames(tester, 8);
    color = await paint(tester);
    same(color, offAt, [caption], '离得远的先退');
    same(color, onAt, [nearSwitch]);
    await frames(tester, 30);
    color = await paint(tester);
    same(color, offAt, all);
  }, variant: desktops);

  testWidgets('断开：内核在收到一半时停完，深蓝接着往回收，不停下来重新起步', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await frames(tester, 60);
    await phase(tester, const ProxyStopping());
    await frames(tester, 6);
    await phase(tester, const ProxyStopped());
    // 一共 200 毫秒，已经走了 96
    await frames(tester, 7);
    same(await paint(tester), offAt, all);
  }, variant: desktops);

  testWidgets('连接中：开关四周先冒出一圈停住，不伸到内容面下面', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 40);
    final color = await paint(tester);
    // 浅色：这一圈是淡蓝，不是连上以后的深蓝（开关和旁边的字这时还是浅底上的样子）
    expect(color(nearSwitch), isNot(offAt(nearSwitch)));
    expect(color(nearSwitch).computeLuminance(), greaterThan(0.5));
    same(color, offAt, [center - const Offset(0, 60)]);
    expect(DesktopSidebar.switchHalo, lessThanOrEqualTo(DesktopSidebar.width - DesktopSidebar.switchCenter.dx));
  }, variant: desktops);

  testWidgets('正在连接以后连上：那一圈从淡蓝变成深蓝再铺开，中途没有一帧变回没连上的颜色', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 40);
    var last = (await paint(tester))(nearSwitch).computeLuminance();
    await phase(tester, const ProxyStarted());
    for (var i = 0; i < 24; i++) {
      final now = (await paint(tester))(nearSwitch).computeLuminance();
      expect(now, lessThanOrEqualTo(last + 0.001), reason: '第 $i 帧');
      last = now;
      await tester.pump(const Duration(milliseconds: 16));
    }
    same(await paint(tester), onAt, all);
  }, variant: desktops);

  testWidgets('连上：铺到导航项的时候已经是深蓝，不是发灰的中间色（字正从深变白，压在中间色上看不清）', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 40);
    await phase(tester, const ProxyStarted());
    final nav = center - const Offset(0, 260);
    var covered = 0;
    for (var i = 0; i < 24; i++) {
      final now = (await paint(tester))(nav).computeLuminance();
      if (now < offAt(nav).computeLuminance() - 0.05) {
        covered++;
        expect(now, lessThan(0.08), reason: '第 $i 帧');
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(covered, greaterThan(10));
  }, variant: desktops);

  testWidgets('连上：看得出是从开关往上铺的，头几帧到不了侧栏顶上', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await frames(tester, 3);
    var color = await paint(tester);
    same(color, onAt, [nearSwitch]);
    same(color, offAt, [sidebarTop]);
    await frames(tester, 20);
    color = await paint(tester);
    same(color, onAt, all, '三百多毫秒铺满');
  }, variant: desktops);

  testWidgets('连上的那一刻卡住一帧：恢复时还没盖过侧栏，仍然看得到往外铺', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    final color = await paint(tester);
    same(color, offAt, [sidebarMiddle, sidebarTop]);
  }, variant: desktops);

  testWidgets('铺开时卡住半秒：卡住的时间不算，恢复后接着铺，不会直接跳到铺满', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await tester.pump(const Duration(milliseconds: 500));
    final color = await paint(tester);
    same(color, offAt, [caption]);
  }, variant: desktops);

  testWidgets('系统关了动画：直接换成连上以后的样子，没有圆', (tester) async {
    await learn(tester);
    await pump(tester, still: true);
    await phase(tester, const ProxyStarted());
    same(await paint(tester), onAt, all);
    await phase(tester, const ProxyStopped());
    same(await paint(tester), offAt, all);
  }, variant: desktops);

  testWidgets('打开窗口时已经连着：直接是铺满的底色，不重新铺一遍', (tester) async {
    await learn(tester);
    // 换一棵新的树：这才是「打开窗口时已经连着」，不是开着窗口时连上
    await tester.pumpWidget(const SizedBox());
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await pump(tester);
    final color = await paint(tester);
    same(color, onAt, all);
  }, variant: desktops);
}

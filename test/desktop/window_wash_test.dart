import 'dart:ui' as ui;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/main/shell_rig.dart';

/// 看画出来的颜色：深蓝从窗口下边往上铺，过了侧栏顶上再沿着顶条往右；断开时原路退回去。
/// 侧栏和顶条是同一条前沿，前沿是一段渐变，不是一条线。
void main() {
  late ShellRig rig;
  setUp(() => rig = ShellRig());
  tearDown(() => rig.dispose());

  const size = Size(1000, 700);
  const key = ValueKey('window');

  // 下面几个点都避开文字和按钮，只露出底色
  const bottom = Offset(4, 680);
  const middle = Offset(4, 350);
  const sidebarTop = Offset(4, 40);
  const captionStart = Offset(300, 8);
  const caption = Offset(840, 8);

  const all = [bottom, middle, sidebarTop, captionStart, caption];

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
    for (final at in all) {
      expect(onAt(at), isNot(offAt(at)));
    }
  }

  void same(Color Function(Offset) now, Color Function(Offset) want, List<Offset> points, [String? reason]) {
    for (final at in points) {
      expect(now(at), want(at), reason: '$at ${reason ?? ''}');
    }
  }

  /// 这一点从没连上走到连上走了几成（按红色分量，两头差得最多）。
  double share(Color Function(Offset) now, Offset at) => (now(at).r - offAt(at).r) / (onAt(at).r - offAt(at).r);

  /// 一帧一帧走，记下每个点走了几成，到动画停下为止。
  Future<List<List<double>>> track(WidgetTester tester, [int count = 60]) async {
    final rows = <List<double>>[];
    for (var i = 0; i < count; i++) {
      final now = await paint(tester);
      rows.add([for (final at in all) share(now, at)]);
      await tester.pump(const Duration(milliseconds: 16));
    }
    return rows;
  }

  const desktops = TargetPlatformVariant({TargetPlatform.windows});

  testWidgets('点连接：窗口最下面变成深蓝，停在开关那一行，等结果；上面不动', (tester) async {
    await learn(tester);
    await pump(tester);
    same(await paint(tester), offAt, all);
    await phase(tester, const ProxyStarting());
    await frames(tester, 16);
    final color = await paint(tester);
    same(color, onAt, [bottom]);
    same(color, offAt, [const Offset(4, 600), middle, sidebarTop, caption]);
    await frames(tester, 30);
    final later = await paint(tester);
    for (var y = 580; y < 700; y++) {
      expect(later(Offset(4, y.toDouble())), color(Offset(4, y.toDouble())), reason: '停住了');
    }
  }, variant: desktops);

  testWidgets('连上：从下往上，再沿着顶条往右，一处接一处；每一处只往深走，620 毫秒走完', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 20);
    await phase(tester, const ProxyStarted());
    final rows = await track(tester, 41);
    for (final (i, row) in rows.indexed.skip(1)) {
      for (var p = 0; p < all.length; p++) {
        expect(row[p], greaterThanOrEqualTo(rows[i - 1][p] - 0.02), reason: '第 $i 帧 ${all[p]}');
      }
    }
    final half = [for (var p = 0; p < all.length; p++) rows.indexWhere((row) => row[p] >= 0.5)];
    expect(half, orderedEquals([...half]..sort()));
    expect(half[1], greaterThan(half[0]));
    expect(half[4], greaterThan(half[3]));
    expect(half.last, greaterThan(18), reason: '不会早早就铺完');
    same(await paint(tester), onAt, all);
  }, variant: desktops);

  testWidgets('前沿是一段柔和的渐变；侧栏和顶条交界的地方没有接缝', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 20);
    await phase(tester, const ProxyStarted());
    const edge = DesktopSidebar.width;
    double far(Color a, Color b) =>
        255 * [(a.r - b.r).abs(), (a.g - b.g).abs(), (a.b - b.b).abs()].reduce((x, y) => x > y ? x : y);
    var crossed = 0;
    for (var i = 0; i < 40; i++) {
      final now = await paint(tester);
      for (var y = 60; y < 699; y++) {
        // 刚离开开关那一行时渐变只有 56 高，一个像素的差会到 8 级
        final most = i < 6 ? 8.001 : 5.001;
        expect(far(now(Offset(4, y.toDouble())), now(Offset(4, y + 1.0))), lessThanOrEqualTo(most), reason: '第 $i 帧 y=$y');
      }
      for (var y = 1; y < 30; y++) {
        final left = now(Offset(edge - 1, y.toDouble()));
        expect(far(left, now(Offset(edge, y.toDouble()))), lessThanOrEqualTo(3), reason: '第 $i 帧 y=$y');
        final s = share(now, Offset(edge - 1, y.toDouble()));
        if (s > 0.2 && s < 0.8) crossed++;
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(crossed, greaterThan(0), reason: '要真的看到前沿经过交界');
  }, variant: desktops);

  testWidgets('断开：右上角先退，最后退到窗口下边；360 毫秒退完，然后不再出帧', (tester) async {
    await learn(tester);
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    await phase(tester, const ProxyStopped());
    final rows = await track(tester, 24);
    final half = [for (var p = 0; p < all.length; p++) rows.indexWhere((row) => row[p] < 0.5)];
    expect(half, orderedEquals([...half]..sort((a, b) => b - a)));
    expect(half.last, greaterThan(1));
    same(await paint(tester), offAt, all);
    await frames(tester, 30);
    expect(tester.binding.hasScheduledFrame, isFalse);
  }, variant: desktops);

  testWidgets('断开：内核在退到一半时停完，接着往回退，不停下来重新起步', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await frames(tester, 60);
    await phase(tester, const ProxyStopping());
    await frames(tester, 12);
    await phase(tester, const ProxyStopped());
    // 一共 360 毫秒，已经走了 192
    await frames(tester, 12);
    same(await paint(tester), offAt, all);
  }, variant: desktops);

  testWidgets('断开到一半又点连接：从当时的位置退到开关那一行，不先铺上去，也不跳', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await frames(tester, 60);
    await phase(tester, const ProxyStopped());
    await frames(tester, 9);
    final before = share(await paint(tester), middle);
    await phase(tester, const ProxyStarting());
    final rows = await track(tester, 24);
    expect(rows.first[1], closeTo(before, 0.35));
    for (final (i, row) in rows.indexed.skip(1)) {
      expect(row[1], lessThanOrEqualTo(rows[i - 1][1] + 0.02), reason: '第 $i 帧');
    }
    final color = await paint(tester);
    same(color, onAt, [bottom]);
    same(color, offAt, [middle, sidebarTop, caption]);
  }, variant: desktops);

  testWidgets('连接失败：窗口下边的深蓝 180 毫秒退掉', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarting());
    await frames(tester, 20);
    rig.vpn.push(const VpnState(error: 'x', failure: VpnErrorKind.other));
    await tester.pump();
    await tester.pump();
    await frames(tester, 13);
    same(await paint(tester), offAt, all);
  }, variant: desktops);

  testWidgets('连上的那一刻卡住半秒：卡住的时间不算，恢复后接着铺，不会直接跳到铺满', (tester) async {
    await learn(tester);
    await pump(tester);
    await phase(tester, const ProxyStarted());
    await tester.pump(const Duration(milliseconds: 500));
    same(await paint(tester), offAt, [middle, sidebarTop, caption]);
  }, variant: desktops);

  testWidgets('系统关了动画：直接换成连上以后的样子', (tester) async {
    await learn(tester);
    await pump(tester, still: true);
    await phase(tester, const ProxyStarted());
    await tester.pump();
    same(await paint(tester), onAt, all);
    await phase(tester, const ProxyStopped());
    await tester.pump();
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

  testWidgets('深色主题：内容面的底色跟着外框一起换；等结果时不动，连上以后走到顶才换完', (tester) async {
    const pane = Offset(700, 500);
    Future<void> open() => rig.pump(
      tester,
      width: size.width,
      theme: appTheme(Brightness.dark, connected: rig.vpn.state.proxyState is ProxyStarted),
      builder: (context, child) => RepaintBoundary(
        key: key,
        child: WindowWash(child: WindowCaptionBar(child: child!)),
      ),
    );
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await open();
    final on = (await paint(tester))(pane);
    rig.vpn.push(const VpnState());
    await tester.pumpWidget(const SizedBox());
    await open();
    final off = (await paint(tester))(pane);
    expect(on, isNot(off));
    await phase(tester, const ProxyStarting());
    await frames(tester, 20);
    expect((await paint(tester))(pane), off, reason: '还没有结果');
    await phase(tester, const ProxyStarted());
    final seen = <Color>[];
    for (var i = 0; i < 40; i++) {
      await frames(tester, 1);
      seen.add((await paint(tester))(pane));
    }
    expect(seen.last, on);
    expect(seen.toSet().length, greaterThan(5), reason: '一点一点换');
  }, variant: desktops);
}

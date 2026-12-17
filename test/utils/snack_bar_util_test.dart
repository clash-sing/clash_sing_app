import 'dart:io';

import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/tv_mode_helper.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, {bool still = false}) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: MaterialApp(
        theme: lightTheme,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: SizedBox.expand()),
      ),
    ),
  );
  final toast = find.byKey(const ValueKey('toast'));

  /// [global] 这一点从胶囊往上数，每一层的裁剪范围都盖住它。
  ///
  /// 胶囊外面那一层（SnackBar 自己的 Material 等）如果按某个形状裁剪，裁剪范围必须盖住
  /// 胶囊里看得见的东西。不裁剪的层不算。
  /// 同一条提示显示了几份时，用 [of] 指定是哪一份胶囊。
  bool insideEveryClip(WidgetTester tester, Offset global, {Finder? of}) {
    RenderObject? node = tester.renderObject(of ?? toast);
    while (node != null && node is! RenderView) {
      if (node is RenderBox) {
        final local = node.globalToLocal(global);
        Path? clip;
        if (node is RenderPhysicalShape && node.clipBehavior != Clip.none) {
          clip = node.clipper?.getClip(node.size);
        } else if (node is RenderClipPath && node.clipBehavior != Clip.none) {
          clip = node.clipper?.getClip(node.size) ?? (Path()..addRect(Offset.zero & node.size));
        } else if (node is RenderClipRRect && node.clipBehavior != Clip.none) {
          clip = Path()..addRRect(node.clipper?.getClip(node.size) ?? node.borderRadius.resolve(node.textDirection).toRRect(Offset.zero & node.size));
        } else if (node is RenderClipRect && node.clipBehavior != Clip.none) {
          clip = Path()..addRect(node.clipper?.getClip(node.size) ?? Offset.zero & node.size);
        }
        if (clip != null && !clip.contains(local)) return false;
      }
      node = node.parent;
    }
    return true;
  }

  test('停留多久按字数算：一句短话约两秒，长的多留一会儿（最长七秒半，出错的八秒）；带按钮的至少四秒', () {
    final short = SnackBarUtil.readTime('这个分组自动选节点');
    expect(short, greaterThanOrEqualTo(const Duration(milliseconds: 1800)));
    expect(short, lessThanOrEqualTo(const Duration(milliseconds: 2400)));
    final long = SnackBarUtil.readTime('订阅更新失败：服务器返回了一段很长很长的报错，里面还有网址和状态码，要多看一会儿才看得完');
    expect(long, greaterThan(short));
    expect(long, lessThanOrEqualTo(const Duration(milliseconds: 7500)));
    expect(SnackBarUtil.readTime('好', withAction: true), greaterThanOrEqualTo(const Duration(seconds: 4)));
    // 出错的多留半秒
    expect(SnackBarUtil.readTime('这个分组自动选节点', error: true), greaterThan(short));
  });

  testWidgets('样子和别处一致：居中的胶囊，13 号半粗，反色（深底浅字）；外面那一层是透明的', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.show('这个分组自动选节点');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.backgroundColor, Colors.transparent);
    expect(bar.elevation, 0);
    expect(bar.duration, SnackBarUtil.readTime('这个分组自动选节点'));

    final tone = AppTone.resolve(Brightness.light, connected: false);
    final box = tester.widget<DecoratedBox>(toast);
    expect((box.decoration as ShapeDecoration).color, tone.ink);
    final text = tester.widget<Text>(find.text('这个分组自动选节点'));
    expect(text.style!.fontSize, 13);
    expect(text.style!.fontWeight, FontWeight.w600);
    expect(text.style!.color, tone.page);
    // 胶囊按内容定宽、居中，不是通栏的一条
    final rect = tester.getRect(toast);
    final screen = tester.getRect(find.byType(Scaffold));
    expect(rect.width, lessThan(screen.width - 60));
    expect(rect.center.dx, closeTo(screen.center.dx, 1));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('出现时从下面浮上来（位移加淡入，200ms）；系统关了动画就直接在位', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.show('提示');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final early = tester.getRect(find.text('提示')).top;
    await tester.pump(const Duration(milliseconds: 400));
    final settled = tester.getRect(find.text('提示')).top;
    expect(early, greaterThan(settled));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    await pumpApp(tester, still: true);
    SnackBarUtil.show('提示二');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final a = tester.getRect(find.text('提示二')).top;
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getRect(find.text('提示二')).top, a);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('入场动画还是原来的：出现的中途只露出下面一截，走完才完整', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    SnackBarUtil.show('已保存');
    await tester.pump();
    // 框架的入场是 250 毫秒、从下往上展开：靠的是外层 SnackBar 的裁剪范围从底边往上长。
    // 走到 150 毫秒时长到一半多一点，只露出胶囊的下面一截。
    // 外层不裁剪的话（clipBehavior: Clip.none），这时整颗胶囊已经画出来，入场就只剩淡入
    await tester.pump(const Duration(milliseconds: 150));
    final showing = tester.getRect(toast);
    expect(insideEveryClip(tester, showing.bottomLeft + const Offset(12, -6)), isTrue, reason: '下面一截已经露出来');
    expect(insideEveryClip(tester, showing.topLeft + const Offset(12, 6)), isFalse, reason: '上半截还露不出来');

    await tester.pump(const Duration(milliseconds: 400));
    final settled = tester.getRect(toast);
    expect(insideEveryClip(tester, settled.topLeft + const Offset(12, 6)), isTrue, reason: '入场走完，整个胶囊都露出来');
    await tester.pumpAndSettle();
  });

  testWidgets('点一下就收起；到时间自己收起', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.show('点我');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('点我'));
    await tester.pumpAndSettle();
    expect(find.text('点我'), findsNothing);

    SnackBarUtil.show('等一等');
    await tester.pump();
    // 计时从它完全出现以后开始
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(SnackBarUtil.readTime('等一等') + const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('等一等'), findsNothing);
  });

  testWidgets('成功提示不用绿色（绿色只留给延迟）；出错的也是同一种胶囊，前面多一个叹号标记', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.showSuccess('ok');
    await tester.pump();
    final tone = AppTone.resolve(Brightness.light, connected: false);
    DecoratedBox capsule() => tester.widget<DecoratedBox>(toast);
    expect((capsule().decoration as ShapeDecoration).color, tone.ink);
    expect(find.byKey(const ValueKey('toast-error-mark')), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));

    SnackBarUtil.showError('出错了');
    await tester.pump();
    expect((capsule().decoration as ShapeDecoration).color, tone.ink);
    expect(find.byKey(const ValueKey('toast-error-mark')), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('新的提示来了，旧的马上让位，不排队', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.show('第一条');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    SnackBarUtil.show('第二条');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('第二条'), findsOneWidget);
    expect(find.text('第一条'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('带按钮、文案多行：文字上下不贴着胶囊的边；一行放不下时按钮换到下一行，文案不被截断', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    const long = '通知权限已被永久拒绝，请到系统设置里打开通知权限，否则连接后看不到状态通知，也收不到断开提醒';
    SnackBarUtil.showError(long, action: SnackBarAction(label: '重新连接', onPressed: () {}));
    await tester.pumpAndSettle();
    final capsule = tester.getRect(toast);
    final text = tester.getRect(find.text(long));
    expect(text.top - capsule.top, greaterThanOrEqualTo(8));
    expect(capsule.bottom - text.bottom, greaterThanOrEqualTo(8));
    final paragraph = tester.renderObject<RenderParagraph>(find.text(long));
    expect(paragraph.didExceedMaxLines, isFalse);
    // 按钮整个在胶囊里，可点 48
    final button = tester.getRect(find.widgetWithText(TextButton, '重新连接'));
    expect(button.height, greaterThanOrEqualTo(48));
    expect(capsule.contains(button.topLeft) && capsule.contains(button.bottomRight - const Offset(0.1, 0.1)), isTrue);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('多行的胶囊不被外层裁掉：文字和按钮的四个角都在每一层裁剪范围之内', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    const long = '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时；可在「设置」>「应用」>「示例应用」>「权限」中允许。';
    SnackBarUtil.showError(long, action: SnackBarAction(label: '去设置', onPressed: () {}));
    await tester.pumpAndSettle();

    final text = tester.getRect(find.text(long));
    final button = tester.getRect(find.widgetWithText(TextButton, '去设置'));
    // 第一行文字一般排满，右上角最容易被圆角切到；按钮在右下角
    for (final r in [text, button]) {
      final inner = r.deflate(0.5);
      for (final p in [inner.topLeft, inner.topRight, inner.bottomLeft, inner.bottomRight]) {
        expect(insideEveryClip(tester, p), isTrue, reason: '$p（${r == text ? '文字' : '按钮'}）被裁掉了');
      }
    }
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
  });

  testWidgets('出错的多行提示：叹号对着第一行文字，不落到整块的中间', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    const long = '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时；可在「设置」>「应用」>「示例应用」>「权限」中允许。';
    final mark = find.byKey(const ValueKey('toast-error-mark'));
    // 带按钮（按钮换到下一行）和不带按钮两种
    for (final action in [SnackBarAction(label: '去设置', onPressed: () {}), null]) {
      SnackBarUtil.showError(long, action: action);
      await tester.pumpAndSettle();
      final text = tester.getRect(find.text(long));
      final firstLine = tester.renderObject<RenderParagraph>(find.text(long)).preferredLineHeight;
      expect(text.height, greaterThan(firstLine * 2), reason: '这句要排成多行才测得到');
      final dy = tester.getRect(mark).center.dy;
      expect(dy, greaterThanOrEqualTo(text.top), reason: action == null ? '不带按钮' : '带按钮');
      expect(dy, lessThanOrEqualTo(text.top + firstLine), reason: action == null ? '不带按钮' : '带按钮');
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('多行带按钮的胶囊：按钮右下角和胶囊右上角的文字区都点得到', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    const long = '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时；可在「设置」>「应用」>「示例应用」>「权限」中允许。';
    var pressed = 0;
    SnackBarUtil.showError(long, action: SnackBarAction(label: '去设置', onPressed: () => pressed++));
    await tester.pumpAndSettle();
    // 按钮换到下一行靠右，贴近外层的右下角：整个按钮矩形都要响应按钮
    final button = tester.getRect(find.widgetWithText(TextButton, '去设置'));
    expect(button.height, greaterThanOrEqualTo(48));
    await tester.tapAt(button.bottomRight - const Offset(3, 3));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(toast, findsNothing);

    // 胶囊右上角的文字区：点一下收起
    SnackBarUtil.showError(long, action: SnackBarAction(label: '去设置', onPressed: () => pressed++));
    await tester.pumpAndSettle();
    final text = tester.getRect(find.text(long));
    await tester.tapAt(text.topRight + const Offset(-3, 3));
    await tester.pumpAndSettle();
    expect(toast, findsNothing, reason: '点胶囊右上角的文字区，提示应当收起');
    expect(pressed, 1);
  });

  testWidgets('出错的单行提示不带按钮：胶囊 40 高，叹号和文字在同一条中线上', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.showError('连接失败');
    await tester.pumpAndSettle();
    expect(tester.getSize(toast).height, moreOrLessEquals(40, epsilon: 0.5));
    final text = tester.getRect(find.text('连接失败')).center.dy;
    expect((tester.getRect(find.byKey(const ValueKey('toast-error-mark'))).center.dy - text).abs(), lessThan(1));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  group('2 倍字号、出错、不带按钮', () {
    Future<void> pumpLarge(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: const Scaffold(body: SizedBox.expand())),
      );
    }

    testWidgets('单行的出错提示和同字号不出错的单行提示一样高', (tester) async {
      await pumpLarge(tester);
      SnackBarUtil.show('已保存');
      await tester.pumpAndSettle();
      final plain = tester.getSize(toast).height;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      SnackBarUtil.showError('已保存');
      await tester.pumpAndSettle();
      expect(tester.getSize(toast).height, moreOrLessEquals(plain, epsilon: 0.5));
      final text = tester.getRect(find.text('已保存')).center.dy;
      expect((tester.getRect(find.byKey(const ValueKey('toast-error-mark'))).center.dy - text).abs(), lessThan(1));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('多行的出错提示：叹号中心落在第一行文字的上下界内', (tester) async {
      await pumpLarge(tester);
      const long = '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时。';
      SnackBarUtil.showError(long);
      await tester.pumpAndSettle();
      final text = tester.getRect(find.text(long));
      final firstLine = tester.renderObject<RenderParagraph>(find.text(long)).preferredLineHeight;
      expect(text.height, greaterThan(firstLine * 2), reason: '这句要排成多行才测得到');
      final dy = tester.getRect(find.byKey(const ValueKey('toast-error-mark'))).center.dy;
      expect(dy, greaterThanOrEqualTo(text.top));
      expect(dy, lessThanOrEqualTo(text.top + firstLine));
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('出错的单行提示带按钮：胶囊仍是 48 高，叹号、文字、按钮在同一条中线上', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.showError('连接失败', action: SnackBarAction(label: '重试', onPressed: () {}));
    await tester.pumpAndSettle();
    expect(tester.getSize(toast).height, moreOrLessEquals(48, epsilon: 0.5));
    final text = tester.getRect(find.text('连接失败')).center.dy;
    expect((tester.getRect(find.byKey(const ValueKey('toast-error-mark'))).center.dy - text).abs(), lessThan(2));
    expect((tester.getRect(find.widgetWithText(TextButton, '重试')).center.dy - text).abs(), lessThan(1));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('带按钮、一行放得下：胶囊高 48，按钮在文案右边同一行', (tester) async {
    await pumpApp(tester);
    SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}));
    await tester.pumpAndSettle();
    expect(tester.getSize(toast).height, moreOrLessEquals(48, epsilon: 0.5));
    final text = tester.getRect(find.text('已保存，重新连接后生效'));
    final button = tester.getRect(find.widgetWithText(TextButton, '重新连接'));
    expect(button.left, greaterThan(text.right));
    expect((button.center.dy - text.center.dy).abs(), lessThan(1));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('提示条显示期间，底部栏那一带（屏幕最下面 92 以内）照常能点', (tester) async {
    // 这是手机上的事（底部有悬浮栏）：用手机的宽度，高度保持测试默认的 600
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var bar = 0;
    var power = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
          body: Stack(
            children: [
              // 和手机主框架一样：悬浮的导航在页面里面（不是 Scaffold 的 bottomNavigationBar），离底 12、高 68
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                height: 68,
                child: Row(
                  children: [
                    Expanded(child: GestureDetector(key: const ValueKey('bar'), behavior: HitTestBehavior.opaque, onTap: () => bar++)),
                    SizedBox(width: 68, child: GestureDetector(key: const ValueKey('power'), behavior: HitTestBehavior.opaque, onTap: () => power++)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}));
    await tester.pumpAndSettle();
    expect(toast, findsOneWidget);
    // 胶囊在那一带的上面，不压着它
    expect(tester.getRect(toast).bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('bar'))).top));
    await tester.tap(find.byKey(const ValueKey('power')));
    await tester.tap(find.byKey(const ValueKey('bar')));
    expect(power, 1);
    expect(bar, 1);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  for (final size in const [Size(1100, 700), Size(412, 900)]) {
    testWidgets('提示条显示期间，胶囊两边透明的地方照常能点，点胶囊仍然收起它（${size.width.toInt()} 宽）', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => taps.add(d.globalPosition),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      SnackBarUtil.showError('连接后才能用');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final capsule = tester.getRect(toast);
      // 宽窗口的左下角是桌面侧栏的连接开关；胶囊左右两边是页面最下面一行
      final beside = [
        Offset(capsule.left - 20, capsule.center.dy),
        Offset(capsule.right + 20, capsule.center.dy),
        if (size.width >= 720) Offset(170, capsule.center.dy),
      ];
      for (final p in beside) {
        await tester.tapAt(p);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(taps.length, beside.length, reason: '胶囊外面的点击被提示条吞掉了');
      expect(toast, findsOneWidget);

      await tester.tapAt(capsule.center);
      await tester.pumpAndSettle();
      expect(taps.length, beside.length, reason: '点在胶囊上的不该漏到下面');
      expect(toast, findsNothing);
    });
  }

  test('很长的一句（带操作步骤的出错提示）：最多留到 8 秒，来得及读完', () {
    final long = '通知权限被关了，连接状态不会出现在通知栏。请到系统设置 → 应用 → 通知里打开。' * 3;
    expect(SnackBarUtil.readTime(long, error: true), const Duration(seconds: 8));
    expect(SnackBarUtil.readTime(long), const Duration(milliseconds: 7500));
    // 短句不变
    expect(SnackBarUtil.readTime('已保存'), const Duration(seconds: 2));
  });

  testWidgets('提示显示期间页面被挪到别的父节点下（尺寸不变）：胶囊两边仍点到下面', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = GlobalKey();
    final taps = <Offset>[];
    var wrapped = false;
    late StateSetter setOuter;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: StatefulBuilder(
          builder: (context, setState) {
            setOuter = setState;
            final scaffold = KeyedSubtree(
              key: page,
              child: Scaffold(
                body: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => taps.add(d.globalPosition),
                  child: const SizedBox.expand(),
                ),
              ),
            );
            // 多包一层不改约束：挪过去之后不会重新排版
            return wrapped ? Padding(padding: EdgeInsets.zero, child: scaffold) : scaffold;
          },
        ),
      ),
    );
    SnackBarUtil.show('连接后才能用');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    setOuter(() => wrapped = true);
    await tester.pump();
    final capsule = tester.getRect(toast);
    final beside = [Offset(capsule.left - 20, capsule.center.dy), Offset(capsule.right + 20, capsule.center.dy)];
    for (final p in beside) {
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(taps.length, beside.length, reason: '挪过去之后胶囊外面的点击又被吞掉了');
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  for (final scaledFirst in const [true, false]) {
    testWidgets('两个一样宽的根 Scaffold、文字比例不同：两份外层一样大，胶囊不一样宽，宽的那份胶囊的边不被裁掉、点得到（${scaledFirst ? '放大的在前' : '放大的在后'}）', (tester) async {
      tester.view.physicalSize = const Size(980, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(double scale) => Expanded(
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: scaledFirst ? [page(1.3), page(1.0)] : [page(1.0), page(1.3)],
          ),
        ),
      );
      SnackBarUtil.show('已保存', action: SnackBarAction(label: '重新连接', onPressed: () {}));
      await tester.pumpAndSettle();
      expect(toast, findsNWidgets(2));
      final first = tester.getRect(toast.at(0));
      final second = tester.getRect(toast.at(1));
      final wideFinder = first.width > second.width ? toast.at(0) : toast.at(1);
      final wide = tester.getRect(wideFinder);
      expect((first.width - second.width).abs(), greaterThan(5), reason: '两份胶囊要不一样宽才测得到');
      for (final p in [wide.centerLeft + const Offset(3, 0), wide.centerRight - const Offset(3, 0)]) {
        expect(insideEveryClip(tester, p, of: wideFinder), isTrue, reason: '$p（宽的那份胶囊）被裁掉了');
      }
      await tester.tapAt(wide.centerLeft + const Offset(3, 0));
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '点在宽的那份胶囊边上，提示应当收起');
    });
  }

  testWidgets('应用的主题不是悬浮式、提示条所在处的主题是悬浮式并且定了宽度：照常显示，不出错', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme.copyWith(snackBarTheme: lightTheme.snackBarTheme.copyWith(behavior: SnackBarBehavior.fixed)),
        scaffoldMessengerKey: scaffoldMessengerKey,
        builder: (context, child) => Theme(
          data: Theme.of(context).copyWith(
            snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, width: 400),
          ),
          child: child!,
        ),
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );
    SnackBarUtil.show('这个分组自动选节点');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(toast, findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('胶囊的圆头不被外层的裁剪切到边：左右边缘外半个像素仍在裁剪范围之内', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    SnackBarUtil.show('这个分组自动选节点');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final capsule = tester.getRect(toast);
    // 胶囊的宽度一般是小数，边缘的那一列像素是半透明的抗锯齿，硬裁剪正好落在边上会把它切掉
    expect(insideEveryClip(tester, Offset(capsule.left - 0.5, capsule.center.dy)), isTrue);
    expect(insideEveryClip(tester, Offset(capsule.right + 0.5, capsule.center.dy)), isTrue);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  // 外层左右只比胶囊多盖 1 像素：多出来的这 1 像素接住点击，再往外就落到下面的页面
  for (final size in const [Size(1100, 700), Size(412, 900)]) {
    testWidgets('外层接住点击的范围只比胶囊每侧多 1 像素：胶囊外 0.5 像素被外层接住，外 1.5 像素点到下面（${size.width.toInt()} 宽）', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Scaffold(
            body: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => downs.add(e.position),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      final capsule = tester.getRect(toast);
      final outer = tester.getRect(find.ancestor(of: toast, matching: find.byType(Material)).first);
      final caught = [Offset(capsule.left - 0.5, capsule.center.dy), Offset(capsule.right + 0.5, capsule.center.dy)];
      final passed = [Offset(capsule.left - 1.5, capsule.center.dy), Offset(capsule.right + 1.5, capsule.center.dy)];
      for (final p in [...caught, ...passed]) {
        expect(outer.contains(p), isTrue, reason: '$p 要在外层的矩形里面才测得到');
      }
      // 同一帧里四处一起按下，再一起取消（不算点击，提示不收起）
      final gestures = [for (final p in [...caught, ...passed]) await tester.startGesture(p)];
      for (final g in gestures) {
        await g.cancel();
      }
      await tester.pump();
      for (final p in caught) {
        expect(downs.contains(p), isFalse, reason: '胶囊外 0.5 像素的 $p 应当被外层接住，却落到了页面');
      }
      for (final p in passed) {
        expect(downs.contains(p), isTrue, reason: '胶囊外 1.5 像素的 $p 应当落到页面，却被外层接住了');
      }
      expect(toast, findsOneWidget);
    });
  }

  testWidgets('主题不是悬浮式、左边有安全区（横放的手机）：胶囊整颗都在裁剪范围之内，靠边处点得到', (tester) async {
    tester.view.physicalSize = const Size(900, 412);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(left: 44);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme.copyWith(
          snackBarTheme: lightTheme.snackBarTheme.copyWith(behavior: SnackBarBehavior.fixed),
        ),
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );
    SnackBarUtil.show('这个分组自动选节点');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final capsule = tester.getRect(toast);
    for (final p in [capsule.centerLeft + const Offset(4, 0), capsule.centerRight - const Offset(4, 0)]) {
      expect(insideEveryClip(tester, p), isTrue, reason: '$p 被裁掉了');
    }
    await tester.tapAt(capsule.centerLeft + const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(toast, findsNothing, reason: '点胶囊靠边处应该收起它');
  });

  testWidgets('长文案最多排 8 行（原来 4 行会把后半句操作步骤截掉）', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: const Scaffold(body: SizedBox())),
    );
    final long = 'Notifications are off, so the connection status will not show. Open system Settings, Apps, Notifications to turn them on. ' * 2;
    SnackBarUtil.showError(long);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Text>(find.text(long)).maxLines, 8);
    await tester.pumpAndSettle(const Duration(seconds: 9));
  });

  // 外层按形状裁剪、判断点击用的路径算一次就留着，外层的尺寸变了才重算。胶囊重新排版、宽度变了而外层
  // 没变时（带按钮的单行提示被按钮撑到 48 高，字号在 1.0 和 1.2 之间变），路径也要跟着变
  for (final grow in const [true, false]) {
    testWidgets('胶囊宽度变了、外层尺寸没变：新胶囊的边点得到，缩进去露出的地方点到下面（${grow ? '变宽' : '变窄'}）', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = grow ? 1.0 : 1.2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final taps = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => taps.add(d.globalPosition),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}));
      await tester.pumpAndSettle();
      final outer = find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first;
      final outerBefore = tester.getRect(outer);
      final before = tester.getRect(toast);
      // 先按旧的宽度画过、点过一次（胶囊旁边），外层的路径已经算好留着
      await tester.tapAt(Offset(before.left - 20, before.center.dy));
      await tester.pump();
      expect(taps, hasLength(1));

      tester.platformDispatcher.textScaleFactorTestValue = grow ? 1.2 : 1.0;
      await tester.pump();
      expect(tester.getRect(outer), outerBefore, reason: '外层的尺寸不变');
      final after = tester.getRect(toast);
      expect(after.width, grow ? greaterThan(before.width + 12) : lessThan(before.width - 12), reason: '胶囊的宽度变了');
      if (grow) {
        // 变宽后胶囊的左右边缘：原来在旧胶囊外面
        await tester.tapAt(Offset(after.right - 3, after.center.dy));
        await tester.pumpAndSettle();
        expect(taps, hasLength(1), reason: '点在变宽后的胶囊边上，不该漏到下面');
        expect(toast, findsNothing, reason: '点在变宽后的胶囊边上，提示应当收起');
      } else {
        // 原来胶囊的左右边缘：变窄后露出来，是下面的页面
        for (final p in [Offset(before.left + 3, before.center.dy), Offset(before.right - 3, before.center.dy)]) {
          await tester.tapAt(p);
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(taps, hasLength(3), reason: '胶囊变窄后露出来的地方被提示条吞掉了');
        expect(toast, findsOneWidget);
        await tester.tapAt(after.center);
        await tester.pumpAndSettle();
        expect(taps, hasLength(3));
        expect(toast, findsNothing);
      }
    });
  }

  // 同一个 ScaffoldMessenger 下有两个根 Scaffold 时（桌面上打开对话框式的页面，底下的主页面还在），
  // 一条提示两边各显示一份。两份的外层不一样宽，长句在宽的那份排到 420，在窄的那份被外层限得更窄
  for (final wideFirst in const [true, false]) {
    testWidgets('一条提示同时显示在两个不一样宽的根 Scaffold 上：每份的胶囊边都点得到，两边点到下面（${wideFirst ? '窄的后排版' : '宽的后排版'}）', (tester) async {
      tester.view.physicalSize = const Size(980, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <double, List<Offset>>{600: [], 380: []};
      Widget page(double width) => SizedBox(
        width: width,
        child: Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => taps[width]!.add(d.globalPosition),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: wideFirst ? [page(600), page(380)] : [page(380), page(600)],
          ),
        ),
      );
      const long = '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时；可在「设置」>「应用」>「示例应用」>「权限」中允许。';
      SnackBarUtil.show(long);
      await tester.pumpAndSettle();
      expect(toast, findsNWidgets(2));
      final rects = [tester.getRect(toast.at(0)), tester.getRect(toast.at(1))]..sort((a, b) => a.width.compareTo(b.width));
      final narrow = rects[0];
      final wide = rects[1];
      expect(wide.width, greaterThan(narrow.width + 20), reason: '两份胶囊要不一样宽才测得到');

      // 两份胶囊各自的两边：落到各自下面的页面
      for (final p in [
        Offset(wide.left - 20, wide.center.dy),
        Offset(wide.right + 20, wide.center.dy),
        Offset(narrow.left - 7, narrow.center.dy),
        Offset(narrow.right + 7, narrow.center.dy),
      ]) {
        await tester.tapAt(p);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(taps[600], hasLength(2), reason: '宽的那份胶囊两边的点击被吞掉了');
      expect(taps[380], hasLength(2), reason: '窄的那份胶囊两边的点击被吞掉了');
      expect(toast, findsNWidgets(2));

      // 宽的那份胶囊靠边、超出窄的那份胶囊宽度的地方：点在胶囊上，提示收起
      await tester.tapAt(Offset(wide.left + 3, wide.center.dy));
      await tester.pumpAndSettle();
      expect(taps[600], hasLength(2), reason: '点在宽的那份胶囊边上，不该漏到下面');
      expect(toast, findsNothing, reason: '点在宽的那份胶囊边上，提示应当收起');
    });
  }

  // 上面那条用例里，窄的那份胶囊被外层限宽、和外层一样宽，窄的那份外层不论按哪份的宽度裁剪都看不出差别。
  // 这里让两份胶囊都比各自的外层窄（宽的那份页面字号大，胶囊更宽）：窄的那份外层按宽的那份裁剪的话，
  // 窄胶囊两边、外层之内的地方会被吞掉；宽的那份按窄的那份裁剪的话，宽胶囊靠边处点不到
  for (final wideFirst in const [true, false]) {
    testWidgets('两个根 Scaffold 上的胶囊都比各自的外层窄：每份胶囊靠边处点在胶囊上，胶囊外、外层内点到下面（${wideFirst ? '窄的后排版' : '宽的后排版'}）', (tester) async {
      tester.view.physicalSize = const Size(980, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <double, List<Offset>>{600: [], 380: []};
      Widget page(double width) => SizedBox(
        width: width,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(width == 600 ? 1.6 : 1.0)),
            child: Scaffold(
              body: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => taps[width]!.add(d.globalPosition),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: wideFirst ? [page(600), page(380)] : [page(380), page(600)],
          ),
        ),
      );
      const message = '已保存，重新连接后生效';
      SnackBarUtil.show(message, duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(toast, findsNWidgets(2));
      Rect outerOf(int i) => tester.getRect(find.ancestor(of: toast.at(i), matching: find.byType(Material)).first);
      final shown = [(tester.getRect(toast.at(0)), outerOf(0)), (tester.getRect(toast.at(1)), outerOf(1))]
        ..sort((a, b) => a.$1.width.compareTo(b.$1.width));
      final (narrow, narrowOuter) = shown[0];
      final (wide, wideOuter) = shown[1];
      expect(wide.width, greaterThan(narrow.width + 40), reason: '两份胶囊要不一样宽才测得到');

      // 胶囊两边 20 处：仍在各自的外层里面，落到各自下面的页面
      final beside = [
        (Offset(wide.left - 20, wide.center.dy), wideOuter, 600.0),
        (Offset(wide.right + 20, wide.center.dy), wideOuter, 600.0),
        (Offset(narrow.left - 20, narrow.center.dy), narrowOuter, 380.0),
        (Offset(narrow.right + 20, narrow.center.dy), narrowOuter, 380.0),
      ];
      for (final (p, outer, _) in beside) {
        expect(outer.contains(p), isTrue, reason: '$p 要在这一份的外层里面才测得到');
        await tester.tapAt(p);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(taps[600], hasLength(2), reason: '宽的那份胶囊两边、外层之内的点击被吞掉了');
      expect(taps[380], hasLength(2), reason: '窄的那份胶囊两边、外层之内的点击被吞掉了');
      expect(toast, findsNWidgets(2));

      // 每份胶囊左右靠边 3 处：点在胶囊上，提示收起
      final edges = [
        ('窄的那份左边', Offset(narrow.left + 3, narrow.center.dy)),
        ('窄的那份右边', Offset(narrow.right - 3, narrow.center.dy)),
        ('宽的那份左边', Offset(wide.left + 3, wide.center.dy)),
        ('宽的那份右边', Offset(wide.right - 3, wide.center.dy)),
      ];
      for (final (name, p) in edges) {
        if (toast.evaluate().isEmpty) {
          SnackBarUtil.show(message, duration: const Duration(seconds: 30));
          await tester.pumpAndSettle();
        }
        await tester.tapAt(p);
        await tester.pumpAndSettle();
        expect(taps[600]!.length + taps[380]!.length, 4, reason: '点在$name靠边处，不该漏到下面');
        expect(toast, findsNothing, reason: '点在$name靠边处，提示应当收起');
      }
    });
  }

  /// 在 [p] 按下再取消：不算一次点击，提示不会收起。返回这次按下有没有落到下面的页面（页面用 [downs] 记下按下的位置）。
  Future<bool> pressReachesPage(WidgetTester tester, Offset p, List<Offset> downs) async {
    final before = downs.length;
    final gesture = await tester.startGesture(p);
    await gesture.cancel();
    await tester.pump();
    return downs.length > before;
  }

  Widget pressPage(List<Offset> downs) => Scaffold(
    body: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => downs.add(e.position),
      child: const SizedBox.expand(),
    ),
  );

  // 提示显示期间窗口改了宽度（桌面上拖动窗口边缘）：外层跟着变宽变窄，长句的胶囊也跟着变；外层的路径要按新尺寸、
  // 新宽度重算。断点两边的边距不随之改变（显示时定下的），这里只看点击
  for (final (from, to) in const [(1100.0, 800.0), (800.0, 1100.0), (1100.0, 412.0), (412.0, 1100.0)]) {
    testWidgets('提示显示期间窗口改了宽度（${from.toInt()} 宽改成 ${to.toInt()} 宽）：胶囊靠边处点在胶囊上，两边点到下面', (tester) async {
      tester.view.physicalSize = Size(from, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: pressPage(downs)));
      // 短句的胶囊比外层窄，宽度不变；长句的胶囊在窄窗口里被外层限宽
      for (final message in const ['连接后才能用', '本地网络权限已被永久拒绝。开启 VPN 时，访问路由器、NAS 等局域网设备会超时；可在「设置」>「应用」>「示例应用」>「权限」中允许。']) {
        tester.view.physicalSize = Size(from, 700);
        await tester.pumpAndSettle();
        SnackBarUtil.showError(message, duration: const Duration(seconds: 30));
        await tester.pumpAndSettle();
        // 先按旧的尺寸画过、点过一次，外层的路径已经算好留着
        final before = tester.getRect(toast);
        expect(await pressReachesPage(tester, Offset(before.left - 7, before.center.dy), downs), isTrue);

        tester.view.physicalSize = Size(to, 700);
        await tester.pump();
        expect(tester.takeException(), isNull);
        final after = tester.getRect(toast);
        final outer = tester.getRect(find.ancestor(of: toast, matching: find.byType(Material)).first);
        for (final p in [Offset(after.left + 3, after.center.dy), Offset(after.right - 3, after.center.dy)]) {
          expect(await pressReachesPage(tester, p, downs), isFalse, reason: '$message：$p 在改了尺寸后的胶囊边上，不该漏到下面');
        }
        for (final p in [Offset(after.left - 7, after.center.dy), Offset(after.right + 7, after.center.dy)]) {
          expect(await pressReachesPage(tester, p, downs), isTrue, reason: '$message：$p 在改了尺寸后的胶囊旁边，被提示条吞掉了');
        }
        // 胶囊比外层窄时，胶囊两边、外层之内的地方也点到下面
        if (after.width < outer.width - 60) {
          for (final p in [Offset(after.left - 20, after.center.dy), Offset(after.right + 20, after.center.dy)]) {
            expect(await pressReachesPage(tester, p, downs), isTrue, reason: '$message：$p 在胶囊旁边、外层之内，被提示条吞掉了');
          }
        }
        final count = downs.length;
        await tester.tapAt(Offset(after.left + 3, after.center.dy));
        await tester.pumpAndSettle();
        expect(downs, hasLength(count));
        expect(toast, findsNothing, reason: '$message：点在胶囊边上，提示应当收起');
      }
    });
  }

  // 提示显示期间换页：新页面也是根 Scaffold，同一条提示在新页面上也显示一份；提示自带的 Hero 在两页之间飞，
  // 飞行中的、落地后的都是新建的一份，旧的那几份拆掉。落地后（以及返回原页面落地后）可点的那一份照样只有胶囊
  // 接住点击；再改字号（带按钮的单行提示，外层尺寸不变、胶囊变宽变窄），拆掉的那几份不能留下旧的宽度。
  // 新页面比原页面窄（对话框式的页面），两页的外层不一样大，原页面那一份就不会替新页面那一份给出宽度
  for (final readerOn in const [false, true]) {
    testWidgets('提示显示期间换页、再返回：飞的过程中不出错，落地后胶囊靠边处点在胶囊上，两边点到下面（${readerOn ? '开着读屏' : '没开读屏'}）', (tester) async {
      tester.view.physicalSize = const Size(1100, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      if (readerOn) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final first = <Offset>[];
      final second = <Offset>[];
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, navigatorKey: navigator, home: pressPage(first)),
      );
      SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}), duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(toast, findsOneWidget);

      Future<void> fly() async {
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final step in const [Duration(milliseconds: 50), Duration(milliseconds: 100), Duration(milliseconds: 150)]) {
          await tester.pump(step);
          expect(tester.takeException(), isNull, reason: '换页飞到 $step 时出错');
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> check(List<Offset> page, String where) async {
        expect(toast, findsOneWidget, reason: '$where：提示仍在');
        final capsule = tester.getRect(toast);
        for (final p in [Offset(capsule.left + 3, capsule.center.dy), Offset(capsule.right - 3, capsule.center.dy)]) {
          expect(await pressReachesPage(tester, p, page), isFalse, reason: '$where：$p 在胶囊边上，不该漏到下面');
        }
        for (final dx in const [3.0, 20.0]) {
          for (final p in [Offset(capsule.left - dx, capsule.center.dy), Offset(capsule.right + dx, capsule.center.dy)]) {
            expect(await pressReachesPage(tester, p, page), isTrue, reason: '$where：$p 在胶囊旁边，被提示条吞掉了');
          }
        }
        for (final p in [Offset(170, capsule.center.dy)]) {
          expect(await pressReachesPage(tester, p, page), isTrue, reason: '$where：$p 在胶囊旁边，被提示条吞掉了');
        }
      }

      Future<void> checkLanded(List<Offset> page, String where, double scale) async {
        await check(page, where);
        final width = tester.getSize(toast).width;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect((tester.getSize(toast).width - width).abs(), greaterThan(12), reason: '$where：改字号后胶囊的宽度变了');
        await check(page, '$where再改字号');
      }

      navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => Center(child: SizedBox(width: 800, child: pressPage(second)))));
      await fly();
      await checkLanded(second, '换到新页面后', 1.2);

      navigator.currentState!.pop();
      await fly();
      await checkLanded(first, '返回原页面后', 1.0);

      final capsule = tester.getRect(toast);
      final count = first.length;
      await tester.tapAt(capsule.center);
      await tester.pumpAndSettle();
      expect(first, hasLength(count));
      expect(toast, findsNothing, reason: '点在胶囊上，提示应当收起');
    });
  }

  /// 提示在这一帧露出来的那一截：胶囊和外层入场裁剪（框架包在外层外面的 [ClipRect]）的交集。
  Rect visiblePart(WidgetTester tester) {
    final clip = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(ClipRect)).first);
    return tester.getRect(toast).intersect(clip);
  }

  // 入场（从下往上展开、淡入）和收起（直接淡出）的中途，外层仍然挂着、可点：胶囊旁边照样点到下面，
  // 点在已经露出来的那截胶囊上就收起
  for (final size in const [Size(1100, 700), Size(412, 900)]) {
    testWidgets('入场和收起的中途：胶囊两边点到下面，点在露出来的胶囊上收起（${size.width.toInt()} 宽）', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: pressPage(downs)));

      Future<void> tapBeside(String when) async {
        final capsule = tester.getRect(toast);
        final visible = visiblePart(tester);
        expect(visible.height, greaterThan(0), reason: '$when：胶囊要露出一截才测得到');
        final count = downs.length;
        await tester.tapAt(Offset(capsule.left - 20, visible.center.dy));
        await tester.tapAt(Offset(capsule.right + 20, visible.center.dy));
        expect(downs, hasLength(count + 2), reason: '$when：胶囊旁边的点击被提示条吞掉了');
      }

      SnackBarUtil.showError('连接后才能用');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(visiblePart(tester).height, lessThan(tester.getSize(toast).height - 1), reason: '入场中途：只露出下面一截');
      await tapBeside('入场中途');
      final count = downs.length;
      await tester.tapAt(visiblePart(tester).center);
      expect(downs, hasLength(count), reason: '入场中途：点在露出来的胶囊上，不该漏到下面');
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '入场中途：点在露出来的胶囊上，提示应当收起');

      SnackBarUtil.showError('连接后才能用');
      await tester.pumpAndSettle();
      SnackBarUtil.hideCurrent();
      await tester.pump();
      // 收起时高度不变，直接淡出：走到 120 毫秒时还看得见，没有消失
      await tester.pump(const Duration(milliseconds: 120));
      final fade = tester.widget<FadeTransition>(find.descendant(of: find.byType(SnackBar), matching: find.byType(FadeTransition)).first);
      expect(fade.opacity.value, inExclusiveRange(0, 1), reason: '收起中途：正在淡出');
      await tapBeside('收起中途');
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
    });
  }

  /// 同一份外层上胶囊重新排了版之后逐处按一下：现在的胶囊靠边处落在胶囊上，胶囊外面落到下面的页面，
  /// 比上一次的胶囊（[before]）缩进去露出来的地方也落到下面。返回现在的胶囊。
  Future<Rect> checkCapsuleAfterChange(WidgetTester tester, List<Offset> downs, Rect before, String step) async {
    final after = tester.getRect(toast);
    for (final p in [Offset(after.left + 3, after.center.dy), Offset(after.right - 3, after.center.dy)]) {
      expect(await pressReachesPage(tester, p, downs), isFalse, reason: '$step：$p 在现在的胶囊边上，不该漏到下面');
    }
    for (final p in [Offset(after.left - 3, after.center.dy), Offset(after.right + 3, after.center.dy)]) {
      expect(await pressReachesPage(tester, p, downs), isTrue, reason: '$step：$p 在现在的胶囊外面，被提示条吞掉了');
    }
    if (after.width < before.width) {
      for (final p in [Offset(before.left + 3, before.center.dy), Offset(before.right - 3, before.center.dy)]) {
        expect(await pressReachesPage(tester, p, downs), isTrue, reason: '$step：$p 是胶囊变窄后露出来的地方，被提示条吞掉了');
      }
    }
    return after;
  }

  // 同一份外层上胶囊宽度连着变了几次（外层尺寸始终不变）：每一次之后路径都要是新的宽度。改字号会让 SnackBar
  // 重建、把原来的形状装回外层，这本身就会让外层重算一次路径，所以只改一次字号看不出「只在第一次换形状」的错
  for (final grow in const [true, false]) {
    testWidgets('同一份外层上胶囊宽度连着变了几次（改字号，外层尺寸不变）：每次之后新胶囊的边点在胶囊上，缩进去露出的地方点到下面（${grow ? '先变宽再变窄' : '先变窄再变宽'}）', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      final scales = grow ? const [1.0, 1.2, 1.0] : const [1.2, 1.0, 1.2];
      tester.platformDispatcher.textScaleFactorTestValue = scales.first;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final downs = <Offset>[];
      await tester.pumpWidget(MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: pressPage(downs)));
      SnackBarUtil.show('已保存，重新连接后生效', action: SnackBarAction(label: '重新连接', onPressed: () {}), duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      final outer = find.ancestor(of: toast, matching: find.byType(Material)).first;
      final outerSize = tester.getSize(outer);
      var before = tester.getRect(toast);
      expect(await pressReachesPage(tester, Offset(before.left - 20, before.center.dy), downs), isTrue);

      for (final (i, scale) in scales.indexed.skip(1)) {
        final wider = scale > scales[i - 1];
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pump();
        expect(tester.getSize(outer), outerSize, reason: '第 $i 次：外层的尺寸不变');
        final width = tester.getSize(toast).width;
        expect(width, wider ? greaterThan(before.width + 12) : lessThan(before.width - 12), reason: '第 $i 次：胶囊的宽度变了');
        before = await checkCapsuleAfterChange(tester, downs, before, '第 $i 次改字号（${wider ? '变宽' : '变窄'}）');
      }

      final count = downs.length;
      await tester.tapAt(Offset(before.right - 3, before.center.dy));
      await tester.pumpAndSettle();
      expect(downs, hasLength(count));
      expect(toast, findsNothing, reason: '点在胶囊边上，提示应当收起');
    });
  }

  // 胶囊重新排版而 SnackBar 没有重建：加载了字体，所有文字按新的字体重新排版，不经过 build。外层上装的还是上一次
  // 换上的形状，只有再换一个新的形状，外层才按新宽度重算路径。加载的字体这条提示用不到时，文字也重新排版，宽度不变
  testWidgets('同一份外层上胶囊宽度连着变了几次（加载字体重新排版、SnackBar 不重建，再改字号）：宽度不变时点击照旧，变窄后露出的地方点到下面，变宽后新胶囊的边点得到', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // 提示的文字用一个只有这条用例用的字体名：加载前按测试环境默认的方块字排版，加载后换成真实字体，别的用例不受影响
    const family = 'SnackBarWidthProbe';
    final snackBarTheme = lightTheme.snackBarTheme;
    final theme = lightTheme.copyWith(
      snackBarTheme: snackBarTheme.copyWith(contentTextStyle: snackBarTheme.contentTextStyle!.copyWith(fontFamily: family)),
    );
    final downs = <Offset>[];
    await tester.pumpWidget(MaterialApp(theme: theme, scaffoldMessengerKey: scaffoldMessengerKey, home: pressPage(downs)));
    SnackBarUtil.show('Saved, retry', action: SnackBarAction(label: 'Retry', onPressed: () {}), duration: const Duration(seconds: 30));
    await tester.pumpAndSettle();
    final outer = find.ancestor(of: toast, matching: find.byType(Material)).first;
    final outerSize = tester.getSize(outer);
    var before = tester.getRect(toast);
    expect(await pressReachesPage(tester, Offset(before.left - 20, before.center.dy), downs), isTrue);

    Future<void> loadFont(String name) async {
      final bytes = File('assets/fonts/RobotoFlex-600.ttf').readAsBytesSync();
      await tester.runAsync(() => (FontLoader(name)..addFont(Future.value(ByteData.sublistView(bytes)))).load());
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(outer), outerSize, reason: '加载 $name 后：外层的尺寸不变');
    }

    // 用不到的字体：重新排版，宽度和上一次一样
    await loadFont('SnackBarUnusedProbeA');
    expect(tester.getSize(toast).width, before.width, reason: '胶囊的宽度不变');
    before = await checkCapsuleAfterChange(tester, downs, before, '宽度不变再排一次版');

    await loadFont(family);
    expect(tester.getSize(toast).width, lessThan(before.width - 12), reason: '字体加载完，胶囊变窄了');
    before = await checkCapsuleAfterChange(tester, downs, before, '字体加载完、变窄');

    await loadFont('SnackBarUnusedProbeB');
    expect(tester.getSize(toast).width, before.width, reason: '胶囊的宽度不变');
    before = await checkCapsuleAfterChange(tester, downs, before, '变窄后宽度不变再排一次版');

    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await tester.pump();
    expect(tester.getSize(outer), outerSize, reason: '改字号后：外层的尺寸不变');
    expect(tester.getSize(toast).width, greaterThan(before.width + 12), reason: '改字号后胶囊变宽了');
    before = await checkCapsuleAfterChange(tester, downs, before, '改字号、变宽');

    final count = downs.length;
    await tester.tapAt(Offset(before.right - 3, before.center.dy));
    await tester.pumpAndSettle();
    expect(downs, hasLength(count), reason: '点在变宽后的胶囊边上，不该漏到下面');
    expect(toast, findsNothing, reason: '点在变宽后的胶囊边上，提示应当收起');
  });

  /// 胶囊左右两端（胶囊内靠边 3 像素）都在每一层裁剪之内、按下不落到页面，点右端提示收起。
  Future<void> expectEndsOnCapsule(WidgetTester tester, List<Offset> downs, String where) async {
    final capsule = tester.getRect(toast);
    final ends = [capsule.centerLeft + const Offset(3, 0), capsule.centerRight - const Offset(3, 0)];
    for (final p in ends) {
      expect(insideEveryClip(tester, p), isTrue, reason: '$where：胶囊一端的 $p 被外层裁掉了');
      expect(await pressReachesPage(tester, p, downs), isFalse, reason: '$where：胶囊一端的 $p 不该漏到下面');
    }
    await tester.tapAt(ends.last);
    await tester.pumpAndSettle();
    expect(toast, findsNothing, reason: '$where：点胶囊右端，提示应当收起');
  }

  ThemeData withSnackBarBehavior(SnackBarBehavior behavior) =>
      lightTheme.copyWith(snackBarTheme: lightTheme.snackBarTheme.copyWith(behavior: behavior));

  // 提示条怎么排（悬浮式或不是）、外层用什么形状、给不给边距，要出自同一次判断。框架每次重建都按提示条所在处
  // 的主题重新决定怎么排：不是悬浮式时外层里面多一层安全区，胶囊就不在外层正中，按悬浮式选的形状会切掉胶囊一端
  group('提示条的排法与外层的形状出自同一次判断', () {
    Future<ValueNotifier<ThemeData>> pumpThemed(WidgetTester tester, ThemeData theme, List<Offset> downs) async {
      final current = ValueNotifier(theme);
      await tester.pumpWidget(
        ValueListenableBuilder<ThemeData>(
          valueListenable: current,
          builder: (context, theme, _) =>
              MaterialApp(theme: theme, scaffoldMessengerKey: scaffoldMessengerKey, home: pressPage(downs)),
        ),
      );
      return current;
    }

    // 窄窗口不给边距；宽窗口给边距，不是悬浮式的提示条不许有边距
    for (final size in const [Size(700, 412), Size(1100, 700)]) {
      testWidgets('提示显示期间主题从悬浮式换成非悬浮式、左边有安全区：这一条不出错，胶囊两端点得到（${size.width.toInt()} 宽）', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(left: 44);
        addTearDown(tester.view.reset);
        final downs = <Offset>[];
        final theme = await pumpThemed(tester, lightTheme, downs);
        SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
        await tester.pumpAndSettle();
        theme.value = withSnackBarBehavior(SnackBarBehavior.fixed);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '换成非悬浮式的主题后出错');
        await expectEndsOnCapsule(tester, downs, '换成非悬浮式的主题后');
      });
    }

    testWidgets('提示显示期间主题从非悬浮式换成悬浮式：这一条不出错，胶囊两边的点击仍由整个外层接住，点胶囊收起', (tester) async {
      tester.view.physicalSize = const Size(700, 412);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      final theme = await pumpThemed(tester, withSnackBarBehavior(SnackBarBehavior.fixed), downs);
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      theme.value = lightTheme;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '换成悬浮式的主题后出错');
      final capsule = tester.getRect(toast);
      final outer = tester.getRect(find.ancestor(of: toast, matching: find.byType(Material)).first);
      for (final p in [Offset(capsule.left - 20, capsule.center.dy), Offset(capsule.right + 20, capsule.center.dy)]) {
        expect(outer.contains(p), isTrue, reason: '$p 要在外层的矩形里面才测得到');
        expect(await pressReachesPage(tester, p, downs), isFalse, reason: '换成悬浮式的主题后：$p 仍按显示时的整个外层接住');
      }
      await tester.tapAt(capsule.center);
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '换成悬浮式的主题后：点胶囊，提示应当收起');
    });

    testWidgets('根 Scaffold 外面另套了一层非悬浮式的提示条主题（上面的主题是悬浮式）、左边有安全区：胶囊两端点得到', (tester) async {
      tester.view.physicalSize = const Size(700, 412);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(left: 44);
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: SnackBarTheme(
            data: lightTheme.snackBarTheme.copyWith(behavior: SnackBarBehavior.fixed),
            child: pressPage(downs),
          ),
        ),
      );
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectEndsOnCapsule(tester, downs, '根 Scaffold 外面是非悬浮式的提示条主题');
    });
  });

  // 主题打开了关闭按钮时，框架会在胶囊旁边加一个关闭按钮，胶囊就不在外层正中。这条提示自己画胶囊、点一下收起
  group('主题打开了提示条的关闭按钮', () {
    testWidgets('胶囊仍在外层正中，两端点得到，两边点到下面，没有关闭按钮', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme.copyWith(snackBarTheme: lightTheme.snackBarTheme.copyWith(showCloseIcon: true)),
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: pressPage(downs),
        ),
      );
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.close), findsNothing, reason: '外层里出现了关闭按钮');
      final capsule = tester.getRect(toast);
      final outer = tester.getRect(find.ancestor(of: toast, matching: find.byType(Material)).first);
      expect(capsule.center.dx, closeTo(outer.center.dx, 0.5), reason: '胶囊不在外层正中');
      for (final p in [Offset(capsule.left - 20, capsule.center.dy), Offset(capsule.right + 20, capsule.center.dy)]) {
        expect(outer.contains(p), isTrue, reason: '$p 要在外层的矩形里面才测得到');
        expect(await pressReachesPage(tester, p, downs), isTrue, reason: '打开关闭按钮的主题下：$p 在胶囊旁边，被提示条吞掉了');
      }
      await expectEndsOnCapsule(tester, downs, '打开关闭按钮的主题下');
    });
  });

  // 框架给提示条外面的拖动收起选点击的接法：既没有边距、主题里也没有 insetPadding 时，整块提示条接住点击，
  // 外层只盖住胶囊也没用。胶囊以外的点击要落到下面，不管主题里有没有 insetPadding
  group('主题里没有 insetPadding', () {
    testWidgets('悬浮式、窄窗口（不给边距）：胶囊两边点到下面，点胶囊收起，往下拖胶囊也收起', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme.copyWith(snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating)),
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: pressPage(downs),
        ),
      );
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      final capsule = tester.getRect(toast);
      final outer = tester.getRect(find.ancestor(of: toast, matching: find.byType(Material)).first);
      for (final p in [Offset(capsule.left - 20, capsule.center.dy), Offset(capsule.right + 20, capsule.center.dy)]) {
        expect(outer.contains(p), isTrue, reason: '$p 要在外层的矩形里面才测得到');
        expect(await pressReachesPage(tester, p, downs), isTrue, reason: '主题里没有 insetPadding：$p 在胶囊旁边，被提示条吞掉了');
      }
      await tester.tapAt(capsule.center);
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '主题里没有 insetPadding：点胶囊，提示应当收起');

      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      await tester.drag(toast, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '主题里没有 insetPadding：往下拖胶囊，提示应当收起');
    });

    testWidgets('不是悬浮式：不出错，点胶囊收起', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final downs = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme.copyWith(snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.fixed)),
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: pressPage(downs),
        ),
      );
      SnackBarUtil.show('这个分组自动选节点', duration: const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tapAt(tester.getRect(toast).center);
      await tester.pumpAndSettle();
      expect(toast, findsNothing, reason: '不是悬浮式、主题里没有 insetPadding：点胶囊，提示应当收起');
    });
  });

  // TV 和手机同一种胶囊：不排队、悬浮；位置在右上角，和页头同一行
  group('TV 的提示条：和手机同一种胶囊，放在右上角', () {
    setUp(() => setTvMode(true));
    tearDown(resetTvMode);

    Future<void> pumpTv(WidgetTester tester, {Size size = const Size(960, 540), double? top, VoidCallback? onTapBelow}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Widget page = Scaffold(
        body: GestureDetector(
          key: const ValueKey('below'),
          behavior: HitTestBehavior.opaque,
          onTap: onTapBelow,
          child: const SizedBox.expand(),
        ),
      );
      if (top != null) page = TvToastTop(top: top, child: page);
      await tester.pumpWidget(MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: page));
    }

    testWidgets('新的一条顶掉旧的', (tester) async {
      await pumpTv(tester);
      SnackBarUtil.show('提示一');
      await tester.pump();
      SnackBarUtil.show('提示二');
      await tester.pumpAndSettle();
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).behavior, SnackBarBehavior.floating);
      expect(find.text('提示一'), findsNothing);
      expect(find.text('提示二'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 13));
    });

    for (final size in const [Size(960, 540), Size(1280, 720)]) {
      testWidgets('和页头同一行：胶囊离上 27、离右 48（${size.width.toInt()} 宽）', (tester) async {
        await pumpTv(tester, size: size);
        SnackBarUtil.show('提示');
        await tester.pumpAndSettle();
        final rect = tester.getRect(toast);
        expect(rect.top, moreOrLessEquals(27, epsilon: 0.01));
        expect(rect.right, moreOrLessEquals(size.width - 48, epsilon: 0.01));
        await tester.pumpAndSettle(const Duration(seconds: 13));
      });
    }

    testWidgets('页面指定了更低的位置（页头右边有按钮）：胶囊放在页头下面', (tester) async {
      await pumpTv(tester, top: 92);
      SnackBarUtil.showError('内核命令出错');
      await tester.pumpAndSettle();
      final rect = tester.getRect(toast);
      expect(rect.top, moreOrLessEquals(92, epsilon: 0.01));
      expect(rect.right, moreOrLessEquals(960 - 48, epsilon: 0.01));
      await tester.pumpAndSettle(const Duration(seconds: 13));
    });

    testWidgets('从上面落下来（位移 10 加淡入），整颗胶囊一直在裁剪范围之内；系统关了动画就直接在位', (tester) async {
      await pumpTv(tester);
      SnackBarUtil.show('提示');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final mid = tester.getRect(toast);
      expect(mid.top, lessThan(27), reason: '中途在最终位置的上面');
      expect(mid.top, greaterThanOrEqualTo(17));
      final opacity = tester.widget<Opacity>(find.ancestor(of: toast, matching: find.byType(Opacity)).first).opacity;
      expect(opacity, lessThan(1));
      for (final corner in [mid.topLeft + const Offset(14, 2), mid.bottomRight - const Offset(14, 2)]) {
        expect(insideEveryClip(tester, corner), isTrue, reason: '入场中途胶囊 $corner 被裁掉');
      }
      await tester.pumpAndSettle();
      final end = tester.getRect(toast);
      expect(end.top, moreOrLessEquals(27, epsilon: 0.01));
      for (final corner in [end.topLeft + const Offset(14, 2), end.bottomRight - const Offset(14, 2)]) {
        expect(insideEveryClip(tester, corner), isTrue);
      }
      await tester.pumpAndSettle(const Duration(seconds: 13));

      // 关了动画：第一帧就在位
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(960, 540), disableAnimations: true),
          child: MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: const Scaffold(body: SizedBox.expand())),
        ),
      );
      SnackBarUtil.show('提示');
      await tester.pump();
      expect(tester.getRect(toast).top, moreOrLessEquals(27, epsilon: 0.01));
      await tester.pumpAndSettle(const Duration(seconds: 13));
    });

    testWidgets('胶囊以外的地方点到下面（遥控器带鼠标时）；点胶囊收起', (tester) async {
      var below = 0;
      await pumpTv(tester, onTapBelow: () => below++);
      SnackBarUtil.show('提示');
      await tester.pumpAndSettle();
      final rect = tester.getRect(toast);
      for (final p in [
        const Offset(480, 300),
        Offset(rect.left - 2, rect.center.dy),
        Offset(rect.center.dx, rect.bottom + 2),
      ]) {
        await tester.tapAt(p);
        await tester.pump();
      }
      expect(below, 3);
      expect(toast, findsOneWidget);
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
    });
  });
}

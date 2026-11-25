import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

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
  bool insideEveryClip(WidgetTester tester, Offset global) {
    RenderObject? node = tester.renderObject(toast);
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

  test('很长的一句（带操作步骤的出错提示）：最多留到 8 秒，来得及读完', () {
    final long = '通知权限被关了，连接状态不会出现在通知栏。请到系统设置 → 应用 → 通知里打开。' * 3;
    expect(SnackBarUtil.readTime(long, error: true), const Duration(seconds: 8));
    expect(SnackBarUtil.readTime(long), const Duration(milliseconds: 7500));
    // 短句不变
    expect(SnackBarUtil.readTime('已保存'), const Duration(seconds: 2));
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
}

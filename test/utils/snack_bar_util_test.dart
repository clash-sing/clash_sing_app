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

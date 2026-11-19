import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 几处布局与读屏问题的回归测试。
void main() {
  Widget app(Widget child, {Locale locale = const Locale('en'), double textScale = 1}) => MaterialApp(
    theme: lightTheme,
    locale: locale,
    localizationsDelegates: S.localizationsDelegates,
    supportedLocales: S.supportedLocales,
    scaffoldMessengerKey: scaffoldMessengerKey,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(body: Center(child: child)),
  );
  // 画出来的高度除以排版的高度：被缩小了多少
  double paintedScale(WidgetTester tester, Finder text) {
    final box = tester.renderObject<RenderBox>(text);
    final painted = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    return painted.height / box.size.height;
  }

  group('放不下时缩小，但有下限（缩得太小等于抵消了系统字号放大）', () {
    const style = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
    // 测试字体每个字符宽 = 字号：'Follow global' 13 个字符，13 号是 169 宽

    testWidgets('FitLabel：放得下不缩；差一点整行缩小（不低于 0.85）；差得多就折两行，不再往下缩', (tester) async {
      Future<void> pump(double width) => tester.pumpWidget(
        app(SizedBox(width: width, height: 48, child: const FitLabel('Follow global', style: style))),
      );
      await pump(200);
      expect(paintedScale(tester, find.text('Follow global')), closeTo(1, 0.001));
      expect(tester.widget<Text>(find.text('Follow global')).maxLines, 1);

      await pump(150); // 约 0.87–0.89（字距算进去以后）：缩小了，但在下限以上
      expect(paintedScale(tester, find.text('Follow global')), inInclusiveRange(kMinFitScale, 0.95));
      expect(tester.widget<Text>(find.text('Follow global')).maxLines, 1);

      await pump(100); // 100 / 169 = 0.59，低于下限
      expect(paintedScale(tester, find.text('Follow global')), greaterThanOrEqualTo(kMinFitScale - 0.001));
      expect(tester.widget<Text>(find.text('Follow global')).maxLines, 2);
      // 整块仍在格子里
      final cell = tester.getRect(find.byType(FitLabel));
      final text = tester.getRect(find.text('Follow global'));
      expect(text.left, greaterThanOrEqualTo(cell.left - 0.5));
      expect(text.right, lessThanOrEqualTo(cell.right + 0.5));
    });

    testWidgets('FitIconLabel（添加订阅页的三块）：放不下到下限时改成图标在上、字在下', (tester) async {
      Future<void> pump(String label, double width) => tester.pumpWidget(
        app(
          SizedBox(
            width: width,
            height: 52,
            child: FitIconLabel(icon: CsIcons.qrCodeScanner, label: label, color: Colors.black),
          ),
        ),
      );
      // 图标 20 + 缝 6 + 5 个字 65 = 91，85 宽里缩到 0.93：仍是一行，图标在左
      await pump('五个字的字', 85);
      expect(paintedScale(tester, find.text('五个字的字')), inInclusiveRange(kMinFitScale, 0.97));
      expect(
        tester.getCenter(find.byIcon(CsIcons.qrCodeScanner)).dx,
        lessThan(tester.getRect(find.text('五个字的字')).left),
      );

      // 'Scan QR code' 12 个字符：26 + 156 = 182，85 宽里要缩到 0.47 → 换排法
      await pump('Scan QR code', 85);
      expect(paintedScale(tester, find.text('Scan QR code')), greaterThanOrEqualTo(kMinFitScale - 0.001));
      expect(
        tester.getRect(find.byIcon(CsIcons.qrCodeScanner)).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Scan QR code')).top + 0.5),
        reason: '图标应在字的上面',
      );
      final cell = tester.getRect(find.byType(FitIconLabel));
      expect(tester.getRect(find.text('Scan QR code')).right, lessThanOrEqualTo(cell.right + 0.5));
      expect(tester.getRect(find.text('Scan QR code')).bottom, lessThanOrEqualTo(cell.bottom + 0.5));
    });
  });

  group('失败原因不被截掉', () {
    testWidgets('主页那一格（最宽 170）：放得下写「Update failed: 原因」；放不下只写原因（图标已经表示失败）', (tester) async {
      Future<void> pump(SyncFailure failure, {double width = 170}) => tester.pumpWidget(
        app(
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: SyncNote(status: SyncStatus.error, failure: failure),
          ),
        ),
      );
      final l10n = await S.delegate.load(const Locale('en'));
      // 'Update failed: timed out' 24 个字符 × 11 = 264：170 里放不下
      await pump(SyncFailure.timeout);
      expect(find.text(l10n.syncFailureTimeout), findsOneWidget);
      expect(find.text(syncFailedText(l10n, SyncFailure.timeout)), findsNothing);
      // 给够宽度：整句
      await pump(SyncFailure.timeout, width: 400);
      expect(find.text(syncFailedText(l10n, SyncFailure.timeout)), findsOneWidget);
    });

    testWidgets('中文默认字号：整句「更新失败：连不上服务器」在 170 里放得下，画面不变', (tester) async {
      final l10n = await S.delegate.load(const Locale('zh'));
      await tester.pumpWidget(
        app(
          // 只换这一小块的文案语言（测试环境没有装中文的 Material 文案）
          Builder(
            builder: (context) => Localizations.override(
              context: context,
              locale: const Locale('zh'),
              delegates: const [S.delegate],
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: const SyncNote(status: SyncStatus.error, failure: SyncFailure.unreachable),
              ),
            ),
          ),
        ),
      );
      expect(find.text(syncFailedText(l10n, SyncFailure.unreachable)), findsOneWidget);
    });
  });

  testWidgets('StatusWord：给了最宽多少，超出就整体缩小，不把那一行撑破', (tester) async {
    Future<void> pump(double max, {double textScale = 1}) => tester.pumpWidget(
      app(StatusWord(word: 'Connection failed', failed: true, maxWidth: max), textScale: textScale),
    );
    // 2 倍字号：9 + 7 + 17 × 32 = 560，远超 200
    await pump(200, textScale: 2);
    expect(tester.getSize(find.byType(StatusWord)).width, lessThanOrEqualTo(200.5));
    expect(tester.takeException(), isNull);
    // 放得下：不缩
    await pump(600);
    expect(paintedScale(tester, find.text('Connection failed')), closeTo(1, 0.001));
  });

  group('PowerHint 放不下就不显示', () {
    setUp(SettingsStorage.mockInit);
    tearDown(() => homeContentBottom.value = 0);

    Widget host() => app(
      SizedBox.expand(
        child: Stack(
          children: [
            const Positioned(
              left: 0,
              right: 0,
              bottom: 100,
              child: PowerHintHost(
                phase: ConnectionPhase.idle,
                hasSubscription: true,
                onHome: true,
                textRight: 14,
                arrowCenterFromRight: 46,
              ),
            ),
          ],
        ),
      ),
    );
    double opacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: find.byKey(const ValueKey('power-hint')), matching: find.byType(AnimatedOpacity)),
        )
        .opacity;

    testWidgets('页面内容的底边在这句话上面：显示', (tester) async {
      homeContentBottom.value = 200;
      await tester.pumpWidget(host());
      await tester.pump();
      expect(opacity(tester), 1);
    });

    testWidgets('页面内容盖到了这句话（矮窗口、分屏、字号很大）：不显示，比露半截好', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      final top = tester.getRect(find.byKey(const ValueKey('power-hint'))).top;
      homeContentBottom.value = top + 20;
      await tester.pump();
      await tester.pump();
      expect(opacity(tester), 0);
      // 内容变短了：再出现
      homeContentBottom.value = top - 20;
      await tester.pump();
      await tester.pump();
      expect(opacity(tester), 1);
    });
  });

  testWidgets('出错提示条的叹号是装饰：读屏只读那句话', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(const SizedBox.expand()));
    SnackBarUtil.showError('出错了');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('出错了'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^!')), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'!\s*出错了|出错了\s*!')), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 6));
    handle.dispose();
  });

  test('读屏名称里的分隔符跟着语言走：英文是半角逗号加空格', () async {
    final en = await S.delegate.load(const Locale('en'));
    final zh = await S.delegate.load(const Locale('zh'));
    expect(en.a11ySeparator, ', ');
    expect(zh.a11ySeparator, '，');
    expect(spokenNodeName('HK 01 | IEPL', en.a11ySeparator), 'HK 01, IEPL');
    expect(spokenNodeName('香港 01|IEPL', zh.a11ySeparator), '香港 01，IEPL');
  });
}

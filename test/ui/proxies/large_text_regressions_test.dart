import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart' show speedLines;
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/steady_fit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 真机（系统字号 1.15）上发现的三处。
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  const r = BorderRadius.all(Radius.circular(8));

  testWidgets('双列的节点块：名字独占第一行，延迟在第二行，不和名字抢宽度；块高还是 48', (tester) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 170,
          height: 48,
          child: ProxyTile(name: '🇭🇰2香港-全网优化(AnyTLS)', delay: 186, tested: true, compact: true, radius: r),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // 第一行放不下的字接到第二行，这里看第一行占的位置
    final name = tester.getRect(find.textContaining('🇭🇰2香港'));
    final delay = tester.getRect(find.textContaining('186', findRichText: true));
    // 延迟在名字下面
    expect(delay.top, greaterThanOrEqualTo(name.bottom - 0.5));
    // 名字用满块宽（170 减左右留白 12 + 10）
    expect(name.width, closeTo(148, 0.5));
    expect(tester.getSize(find.byType(ProxyTile)).height, 48);
  });

  testWidgets('视图面板：系统字号放大后双列用不了，就不显示「视图」这一组，只留排序', (tester) async {
    Widget sheet(bool layout) => ProxiesViewOptions(
      showLayout: layout,
      grid: true,
      sortIndex: 0,
      sortLabels: const ['默认', '名称', '延迟'],
      onLayout: (_) {},
      onSort: (_) {},
    );
    await pump(tester, sheet(true));
    expect(find.text('双列'), findsOneWidget);
    expect(find.text('视图'), findsOneWidget);
    await pump(tester, sheet(false));
    expect(find.text('双列'), findsNothing);
    expect(find.text('单列'), findsNothing);
    expect(find.text('视图'), findsNothing);
    expect(find.text('延迟'), findsOneWidget);
  });

  testWidgets('网速读数：数字变长变短时字的大小不变（按最宽的写法定一次缩放）', (tester) async {
    const style = TextStyle(fontSize: 12);
    Widget strip(String text) => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 90,
        height: 20,
        child: SteadyFit(
          widest: const Text('↑ 1023.9 KB/s  ↓ 1023.9 KB/s', style: style, maxLines: 1),
          child: Text(text, style: style, maxLines: 1),
        ),
      ),
    );
    await pump(tester, strip('↑ 0 B/s  ↓ 0 B/s'));
    final short = tester.getRect(find.text('↑ 0 B/s  ↓ 0 B/s'));
    await pump(tester, strip('↑ 96 B/s  ↓ 917.9 KB/s'));
    final long = tester.getRect(find.text('↑ 96 B/s  ↓ 917.9 KB/s'));
    expect(short.height, closeTo(long.height, 0.01));
    // 缩过（测试字体下最宽的写法比 90 宽），而且靠右、不出格
    expect(short.height, lessThan(12));
    expect(long.right, lessThanOrEqualTo(90.01));
    expect(short.right, closeTo(90, 0.01));
  });

  testWidgets('网速读数分两行：上传在上、下载在下，右边对齐（排成一行时要缩到看不清）', (tester) async {
    const style = TextStyle(fontSize: 11);
    await pump(tester, Align(alignment: Alignment.topLeft, child: speedLines(style, style, '96 B/s', '917.9 KB/s')));
    final up = tester.getRect(find.textContaining('96 B/s', findRichText: true));
    final down = tester.getRect(find.textContaining('917.9 KB/s', findRichText: true));
    expect(down.top, greaterThanOrEqualTo(up.bottom - 0.01));
    expect(up.right, closeTo(down.right, 0.01));
  });

  testWidgets('双列的节点块：延迟写成什么（数字、超时、未测速、带落点），名字都在同一条线上；「超时」不比落点的字小', (tester) async {
    Widget tile(String name, {int delay = 0, bool tested = true, String? via, bool selected = false}) => SizedBox(
      width: 170,
      height: 48,
      child: ProxyTile(name: name, delay: delay, tested: tested, via: via, selected: selected, compact: true, radius: r),
    );
    await pump(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile('甲', delay: 186),
          tile('乙'),
          tile('丙', tested: false),
          tile('丁', delay: 92, via: '戊', selected: true),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    final offsets = [
      for (final n in ['甲', '乙', '丙', '丁']) tester.getTopLeft(find.text(n)).dy - tester.getTopLeft(find.widgetWithText(ProxyTile, n)).dy,
    ];
    for (final o in offsets) {
      expect(o, closeTo(offsets.first, 0.01), reason: '$offsets');
    }
    expect(tester.widget<Text>(find.text('超时')).style!.fontSize, greaterThanOrEqualTo(11));
  });

  testWidgets('确认面板的两颗键：汉字上提到色块正中（真机上原来偏低 5 像素）', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showConfirmSheet(context, title: '切换到「甲」？', confirmLabel: '切换', cancelLabel: '取消'),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final label in ['取消', '切换']) {
      expect(find.ancestor(of: find.text(label), matching: find.byType(CjkLift)), findsOneWidget, reason: label);
    }
  });

  test('选本地订阅文件：Android 上不能按扩展名过滤（系统把 .yaml 登记成 application/octet-stream，过滤后是灰的、点不了），选完再按文件名判断', () {
    for (final ok in ['a.yaml', 'A.YML', 'profile.json', '节点.txt', 'x.y.yaml']) {
      expect(isLocalSubscriptionFileName(ok), isTrue, reason: ok);
    }
    for (final bad in ['a.png', 'yaml', 'a.yaml.zip', '', 'noext']) {
      expect(isLocalSubscriptionFileName(bad), isFalse, reason: bad);
    }
  });
}

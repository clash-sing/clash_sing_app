import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 新界面几个展示组件的行为测试（不依赖 Cubit，数据经参数传入）。
void main() {
  Future<void> pump(WidgetTester tester, Widget child, {Locale locale = const Locale('zh')}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: locale,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: Center(child: SizedBox(width: 340, child: child))),
      ),
    );
    // 连接中有一个不停转的进度指示，不能用 pumpAndSettle
    await tester.pump(const Duration(seconds: 1));
  }

  const power = ValueKey('power-button');

  group('PowerButton', () {
    testWidgets('已连接：读屏名称是「已连接」，是已打开的按钮', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, PowerButton(phase: ConnectionPhase.connected, onTap: () {}));
      expect(
        tester.getSemantics(find.byKey(power)),
        matchesSemantics(
          label: '已连接',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('未连接：点一下触发 onTap', (tester) async {
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.idle, onTap: () => taps++));
      await tester.tap(find.byKey(power));
      expect(taps, 1);
    });

    testWidgets('断开中：不可操作，外圈在转', (tester) async {
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.disconnecting, onTap: () => taps++));
      await tester.tap(find.byKey(power), warnIfMissed: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(taps, 0);
    });

    testWidgets('连接中：外圈在转，点一下触发 onTap，读屏名称是「取消连接」', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.connecting, onTap: () => taps++));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(power)),
        isSemantics(label: '取消连接', isButton: true, isEnabled: true, hasTapAction: true, isToggled: true),
      );
      await tester.tap(find.byKey(power));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('连接失败：可以再点一次重试', (tester) async {
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.failed, onTap: () => taps++));
      await tester.tap(find.byKey(power));
      expect(taps, 1);
    });

    testWidgets('失败阶段红色退回以后：读屏名称仍是「连接失败」，仍然可点（页头也还写着连接失败）', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.connecting, onTap: () {}));
      await pump(tester, PowerButton(phase: ConnectionPhase.failed, onTap: () => taps++));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.byType(PowerButton)).label, contains('连接失败'));
      await tester.tap(find.byType(PowerButton));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('没有订阅：读屏名称是「添加订阅」，点了仍然回调（由外层去提示）', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pump(tester, PowerButton(phase: ConnectionPhase.idle, enabled: false, onTap: () => taps++));
      expect(tester.getSemantics(find.byKey(power)).label, '添加订阅');
      await tester.tap(find.byKey(power));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('从连接中变成失败：红色停一会儿以后退回去，不会一直红着', (tester) async {
      Color ringColor() {
        final box = tester.widget<DecoratedBox>(find.byKey(const ValueKey('power-fill')));
        return ((box.decoration as BoxDecoration).border! as Border).top.color;
      }

      await pump(tester, PowerButton(phase: ConnectionPhase.connecting, onTap: () {}));
      await pump(tester, PowerButton(phase: ConnectionPhase.failed, onTap: () {}));
      final tone = lightTheme.extension<AppTone>()!;
      // 240ms 变红
      await tester.pump(const Duration(milliseconds: 300));
      expect(ringColor(), tone.bad);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(ringColor(), tone.powerRing);
    });
  });

  group('FloatingBar', () {
    testWidgets('选中的一项显示名字，其余只有图标；点另一项回调它的序号', (tester) async {
      final picked = <int>[];
      await pump(
        tester,
        FloatingBar(
          index: 0,
          onDestination: picked.add,
          phase: ConnectionPhase.idle,
          onPower: () {},
          hasSubscription: true,
        ),
      );
      expect(find.text('主页'), findsOneWidget);
      expect(find.text('节点'), findsNothing);
      await tester.tap(find.byIcon(CsIcons.settings));
      expect(picked, [4]);
    });

    testWidgets('底部栏只有四项：主页、节点、订阅、设置。规则是进阶功能，从设置页进', (tester) async {
      await pump(
        tester,
        FloatingBar(index: 0, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
      );
      expect(find.byIcon(CsIcons.playlistAdd), findsNothing);
      expect(find.byIcon(CsIcons.public), findsOneWidget);
      expect(find.byIcon(Icons.language), findsNothing);
      expect(find.byIcon(CsIcons.bookmark), findsOneWidget);
      expect(find.byIcon(CsIcons.settings), findsOneWidget);
    });

    testWidgets('四项以后，没选中的导航项可点的宽和高都不小于 48（340 宽的设计尺寸下）', (tester) async {
      await pump(
        tester,
        Center(
          child: SizedBox(
            width: 316,
            child: FloatingBar(index: 0, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['节点', '订阅', '设置']) {
        final size = tester.getSize(find.bySemanticsLabel(label));
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
      }
    });

    testWidgets('用户把显示调大后页面变窄（逻辑宽度 300）：选中项的名字仍然完整，不被没选中的几项挤掉', (tester) async {
      Future<double> labelWidth(double barWidth) async {
        await pump(
          tester,
          // 外层是固定 340 宽：用 Center 放开，里面的宽度才生效
          Center(
            child: SizedBox(
              width: barWidth,
              child: FloatingBar(index: 4, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getSize(find.text('设置')).width;
      }

      final full = await labelWidth(316);
      final narrow = await labelWidth(276);
      expect(narrow, closeTo(full, 0.5));
    });

    testWidgets('停在规则那一页时（从别处带过来的状态），底部栏标出的是「设置」', (tester) async {
      await pump(
        tester,
        FloatingBar(index: 3, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
      );
      expect(find.text('设置'), findsOneWidget);
    });

    testWidgets('英文界面：导航用短词', (tester) async {
      await pump(
        tester,
        FloatingBar(index: 2, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
        locale: const Locale('en'),
      );
      // 测试字体每个字母是 14 宽的方块，「Profiles」比真实字体宽一倍，栏里放不下时只留图标
      // （真实字体下写得出来，见 floating_bar_english_test.dart）；这里看读屏的名字
      expect(find.bySemanticsLabel('Profiles'), findsOneWidget);
    });
  });

  group('SlideGrid', () {
    testWidgets('点另一块回调它的序号；选中的那块在语义上标为已选', (tester) async {
      final handle = tester.ensureSemantics();
      final picked = <int>[];
      await pump(
        tester,
        SlideGrid(
          count: 3,
          columns: 3,
          selected: 0,
          onSelect: picked.add,
          labelOf: (i) => ['规则', '直连', '全局'][i],
          itemBuilder: (context, i, _) => Center(child: Text(['规则', '直连', '全局'][i])),
        ),
      );
      await tester.tap(find.text('全局'));
      expect(picked, [2]);
      expect(find.bySemanticsLabel('规则'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('规则')), matchesSemantics(
        label: '规则', isButton: true, hasSelectedState: true, isSelected: true,
        hasEnabledState: true, isEnabled: true, hasTapAction: true,
        // 桌面的读屏跟着键盘焦点走，要知道它能聚焦；安卓上不报
        isFocusable: isDesktopPlatform, hasFocusAction: isDesktopPlatform,
      ));
      handle.dispose();
    }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows, TargetPlatform.macOS}));
  });

  group('SubscriptionReadout', () {
    const gb = 1024 * 1024 * 1024;
    final now = DateTime(2026, 11, 17);
    SubscriptionSummary? of({int? used, int? total, DateTime? expire}) =>
        summarizeSubscription(usedBytes: used, totalBytes: total, expireAt: expire, now: now);

    testWidgets('有上限、有到期日：剩余流量和剩余天数', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))));
      expect(find.text('87.3'), findsOneWidget);
      expect(find.text('剩余流量，共 100 GB'), findsOneWidget);
      expect(find.text('104'), findsOneWidget);
      expect(find.text('天'), findsOneWidget);
      expect(find.text('2027-03-01 到期'), findsOneWidget);
    });

    testWidgets('大数字不收字距（相邻两个字的笔画不连上），用不等宽的数字（开头的「1」不缩进去）', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))));
      for (final number in ['87.3', '104']) {
        final style = tester.widget<Text>(find.text(number)).style!;
        expect(style.letterSpacing, 0, reason: number);
        expect(style.fontFeatures, const [FontFeature.proportionalFigures()], reason: number);
      }
    });

    testWidgets('系统字号很大（2 倍）时，流量说明和到期日期可以折成两行，不截成「2027-03-…」', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: SubscriptionReadout(summary: of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))),
          ),
        ),
      );
      expect(tester.widget<Text>(find.text('2027-03-01 到期')).maxLines, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('系统字号调大时，「天」「GB」跟着放大，最多 1.3 倍；大数字不变', (tester) async {
      Future<(double, double)> sizes(double scale) async {
        await pump(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: SubscriptionReadout(summary: of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))),
            ),
          ),
        );
        double size(String text) => tester.renderObject<RenderParagraph>(find.text(text)).getMaxIntrinsicHeight(double.infinity);
        expect(size('GB'), size('天'));
        return (size('天'), size('104'));
      }

      final (unit, number) = await sizes(1);
      expect(await sizes(0.85), (unit, number));
      final (larger, sameNumber) = await sizes(1.2);
      expect(larger, closeTo(unit * 1.2, 1));
      expect(sameNumber, number);
      expect((await sizes(2)).$1, closeTo(unit * 1.3, 1));
    });

    testWidgets('默认字号下，流量说明和到期日期是一行（默认画面不变）', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))));
      expect(tester.widget<Text>(find.text('2027-03-01 到期')).maxLines, 1);
    });

    testWidgets('「长期」这样的词和旁边的数字落在同一条基线上，汉字再略微上提（汉字的底边本来比基线低）', (tester) async {
      // 剩余 9.1 GB：测试字体每个字符都是方块，数字位数多了会被整体缩小，量出来的基线就不准
      await pump(tester, SubscriptionReadout(summary: of(used: (990.9 * gb).round(), total: 1000 * gb, expire: null)));
      double baselineOf(String text) {
        final box = tester.renderObject<RenderParagraph>(find.text(text));
        return tester.getTopLeft(find.text(text)).dy + box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
      }

      final wordSize = tester.widget<Text>(find.text('长期')).style!.fontSize!;
      // 字要够大：不比数字小太多
      expect(wordSize, greaterThanOrEqualTo(34));
      // 基线对齐以后再上提约 0.09 个字高
      expect(baselineOf('长期') - baselineOf('9.1'), closeTo(-0.09 * wordSize, 0.6));
    });

    testWidgets('大字位置上的中文词用随包带的特粗字形，笔画和旁边的数字一样重', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: (990.9 * gb).round(), total: 1000 * gb, expire: null)));
      final style = tester.widget<Text>(find.text('长期')).style!;
      expect(style.fontFamily, 'CsDisplayCjk');
      expect(style.fontWeight, FontWeight.w800);
    });

    test('随包带的特粗中文字形只有几个字：文案里这四个词用到的每个汉字都必须在里面', () {
      // 改了这四个词的文案，要同时重新裁剪 assets/fonts/CsDisplayCjk.ttf 并更新 kDisplayCjkGlyphs
      final used = <String>{};
      for (final file in ['lib/l10n/app_zh.arb', 'lib/l10n/app_zh_Hant.arb']) {
        final arb = jsonDecode(File(file).readAsStringSync()) as Map<String, dynamic>;
        for (final key in ['neverExpires', 'unlimitedData', 'expiredWord', 'todayWord']) {
          used.addAll((arb[key] as String).split(''));
        }
      }
      expect(used.difference(kDisplayCjkGlyphs.split('').toSet()), isEmpty);
      final declared = File('pubspec.yaml').readAsStringSync();
      expect(declared.contains('assets/fonts/CsDisplayCjk.ttf'), isTrue);
      expect(File('assets/fonts/CsDisplayCjk.ttf').existsSync(), isTrue);
    });

    testWidgets('没有到期日写「长期」；不限流量写「不限」', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: 10 * gb, total: 500 * gb)));
      expect(find.text('长期'), findsOneWidget);
      expect(find.text('没有到期日'), findsOneWidget);
      await pump(tester, SubscriptionReadout(summary: of(used: 10 * gb, total: 0, expire: DateTime(2027, 3, 1))));
      expect(find.text('不限'), findsOneWidget);
      expect(find.text('流量不限量'), findsOneWidget);
    });

    testWidgets('已到期、流量用完', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: 120 * gb, total: 100 * gb, expire: DateTime(2026, 11, 14))));
      expect(find.text('已到期'), findsOneWidget);
      expect(find.text('流量已用完，共 100 GB'), findsOneWidget);
    });

    testWidgets('订阅没有提供信息：只有一行说明', (tester) async {
      await pump(tester, const SubscriptionReadout(summary: null));
      expect(find.text('这个订阅没有提供流量和到期信息'), findsOneWidget);
    });

    testWidgets('英文：Never、Unlimited、days', (tester) async {
      await pump(tester, SubscriptionReadout(summary: of(used: 10 * gb, total: 500 * gb)), locale: const Locale('en'));
      expect(find.text('Never'), findsOneWidget);
      await pump(tester, SubscriptionReadout(summary: of(used: 10 * gb, total: 0, expire: DateTime(2027, 3, 1))), locale: const Locale('en'));
      expect(find.text('Unlimited'), findsOneWidget);
      expect(find.text('days'), findsOneWidget);
    });
  });
}

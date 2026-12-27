import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'dart:ui' show Tristate;

import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// 鼠标操作的平台（Windows、macOS、Linux）上的尺寸和底色：行高按鼠标定，没选中的项平时
/// 不画底色，鼠标移上去才有。触控的平台（手机、平板）不变：可点的高度不小于 48，每一项有底色。
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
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

  Widget sidebar({required bool dense}) => Row(
    children: [
      DesktopSidebar(
        index: 0,
        onDestination: (_) {},
        phase: ConnectionPhase.idle,
        hasSubscription: true,
        onPower: () {},
        onLogs: () {},
        dense: dense,
      ),
      const Expanded(child: SizedBox()),
    ],
  );

  Future<TestGesture> hover(WidgetTester tester, Finder target) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(target));
    await tester.pumpAndSettle();
    return mouse;
  }

  group('侧栏导航项', () {
    final item = find.byKey(const ValueKey('slide-grid-item-1'));
    final card = find.byKey(const ValueKey('slide-grid-card-1'));

    testWidgets('鼠标的平台：行高 42（比表格的行高），没选中的平时没有底色，鼠标移上去才有', (tester) async {
      await pump(tester, sidebar(dense: true));
      expect(tester.getSize(item).height, 42);
      expect(card, findsNothing);
      await hover(tester, item);
      expect(card, findsOneWidget);
    });

    testWidgets('鼠标的平台：系统文字放大时导航项跟着长高', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: sidebar(dense: true),
          ),
        ),
      );
      expect(tester.getSize(item).height, 63);
    });

    testWidgets('触控的平台：行高不小于 46，每一项都有底色', (tester) async {
      await pump(tester, sidebar(dense: false));
      expect(tester.getSize(item).height, greaterThanOrEqualTo(46));
      expect(card, findsOneWidget);
    });
  });

  group('节点行', () {
    // 放在一列里：和列表里一样，高度由这一行自己定
    Widget tile({required bool dense, bool selected = false, int delay = 120, bool tested = true}) => Column(
      children: [SizedBox(
        width: 500,
        child: ProxyTile(
          name: 'node-a | example',
          delay: delay,
          tested: tested,
          radius: const BorderRadius.all(Radius.circular(8)),
          dense: dense,
          selected: selected,
          type: 'Shadowsocks',
          onTap: () {},
        ),
      )],
    );

    Color fillOf(WidgetTester tester) {
      final box = tester.widgetList<DecoratedBox>(
        find.descendant(of: find.byType(ProxyTile), matching: find.byType(DecoratedBox)),
      ).map((b) => b.decoration).whereType<BoxDecoration>().firstWhere((d) => d.color != null);
      return box.color!;
    }

    testWidgets('鼠标的平台：一行高 36，写出类型；平时没有底色，鼠标移上去有', (tester) async {
      await pump(tester, tile(dense: true));
      expect(tester.getSize(find.byType(ProxyTile)).height, 36);
      expect(find.text('Shadowsocks'), findsOneWidget);
      expect(fillOf(tester).a, 0);
      await hover(tester, find.byType(ProxyTile));
      final tone = AppTone.of(tester.element(find.byType(ProxyTile)));
      expect(fillOf(tester), DesktopLook.hover(tone));
    });

    testWidgets('鼠标的平台：选中的一行是品牌的淡蓝底加深蓝的粗体字（实心深蓝留给侧栏和分段选择）', (tester) async {
      await pump(tester, tile(dense: true, selected: true));
      final tone = AppTone.of(tester.element(find.byType(ProxyTile)));
      expect(fillOf(tester), DesktopLook.selectedFill(tone));
      final name = tester.widget<RichText>(
        find.descendant(of: find.byType(ProxyTile), matching: find.byType(RichText)).first,
      );
      expect(name.text.style!.color, tone.sel);
      expect(name.text.style!.fontWeight, FontWeight.w700);
    });

    testWidgets('鼠标的平台：名字开头的国旗单独画在名字前面，放大一点；这一行不变高', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            SizedBox(
              width: 500,
              child: ProxyTile(
                name: '🇯🇵 示例 01',
                delay: 120,
                tested: true,
                radius: const BorderRadius.all(Radius.circular(8)),
                dense: true,
                onTap: () {},
              ),
            ),
          ],
        ),
      );
      final flag = tester.widget<Text>(find.text('🇯🇵'));
      expect(flag.style!.fontSize, greaterThan(13));
      expect(find.text('示例 01'), findsOneWidget);
      expect(tester.getSize(find.byType(ProxyTile)).height, 36);
    });

    testWidgets('鼠标的平台：系统文字放大时，延迟那一格和类型一栏跟着变宽，数字不被缩回去', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: tile(dense: true, delay: 1234, tested: true),
          ),
        ),
      );
      final box = tester.getSize(
        find.ancestor(of: find.byType(LatencyText), matching: find.byType(FittedBox)).first,
      );
      expect(box.width, greaterThanOrEqualTo(ProxyTile.latencyWidth * 1.5));
      final type = tester.getSize(find.ancestor(of: find.text('Shadowsocks'), matching: find.byType(SizedBox)).first);
      expect(type.width, greaterThanOrEqualTo(96 * 1.5));
    });

    testWidgets('鼠标的平台：带「正在使用」标记的行，名字和别的行在同一个位置（标记不挤名字，也不让这一行偏上）', (tester) async {
      Widget row(bool inUse) => ProxyTile(
        key: ValueKey('row-$inUse'),
        name: 'node-a',
        delay: 120,
        tested: true,
        radius: const BorderRadius.all(Radius.circular(8)),
        dense: true,
        inUse: inUse,
        type: 'Shadowsocks',
        onTap: () {},
      );
      await pump(tester, Column(children: [row(false), row(true)]));
      Rect nameIn(bool inUse) {
        final tile = find.byKey(ValueKey('row-$inUse'));
        final name = tester.getRect(find.descendant(of: tile, matching: find.byType(RichText)).first);
        return name.shift(-tester.getRect(tile).topLeft);
      }

      expect(nameIn(true).top, nameIn(false).top);
      expect(nameIn(true).left, nameIn(false).left);
      final dot = tester.getRect(find.byKey(const ValueKey('proxy-in-use')));
      final tile = tester.getRect(find.byKey(const ValueKey('row-true')));
      expect(dot.center.dy, closeTo(tile.center.dy, 0.6));
      expect(dot.left, greaterThanOrEqualTo(tile.left));
    });

    testWidgets('鼠标的平台：选中的行行首有一条深蓝的竖条（不只靠底色和悬停的行分开），名字的位置不变；没选中的行没有', (tester) async {
      Widget row(bool selected) => ProxyTile(
        key: ValueKey('sel-$selected'),
        name: 'node-a',
        delay: 120,
        tested: true,
        radius: const BorderRadius.all(Radius.circular(8)),
        dense: true,
        selected: selected,
        type: 'Shadowsocks',
        onTap: () {},
      );
      await pump(tester, Column(children: [row(false), row(true)]));
      Rect nameIn(bool selected) {
        final tile = find.byKey(ValueKey('sel-$selected'));
        final name = tester.getRect(find.descendant(of: tile, matching: find.byType(RichText)).first);
        return name.shift(-tester.getRect(tile).topLeft);
      }

      expect(nameIn(true).left, nameIn(false).left);
      expect(nameIn(true).top, nameIn(false).top);
      final mark = find.byKey(const ValueKey('proxy-selected-mark'));
      expect(find.descendant(of: find.byKey(const ValueKey('sel-false')), matching: mark), findsNothing);
      final bar = tester.getRect(find.descendant(of: find.byKey(const ValueKey('sel-true')), matching: mark));
      final tile = tester.getRect(find.byKey(const ValueKey('sel-true')));
      expect(bar.width, 3);
      expect(bar.height, greaterThanOrEqualTo(14));
      expect(bar.center.dy, closeTo(tile.center.dy, 0.6));
      expect(bar.left, greaterThanOrEqualTo(tile.left));
      expect(bar.right, lessThan(tile.left + nameIn(true).left));
      final tone = AppTone.of(tester.element(mark));
      expect((tester.widget<Container>(mark).decoration! as BoxDecoration).color, tone.sel);
    });

    testWidgets('鼠标的平台：列表行和输入框是 8 的圆角；导航项仍是胶囊', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(PointerDensity.rowRadius, const BorderRadius.all(Radius.circular(8)));
        expect(PointerDensity.radius, BorderRadius.all(Radius.circular(PointerDensity.row / 2)));
        // 一般的拼块在这里画成一行：用行的圆角，不用传进来的那个
        await pump(
          tester,
          Tile(radius: const BorderRadius.all(Radius.circular(20)), onTap: () {}, child: const Text('row')),
        );
        await tester.pumpAndSettle();
        final box = tester.widget<DecoratedBox>(
          find.descendant(of: find.byType(Tile), matching: find.byType(DecoratedBox)).first,
        );
        expect((box.decoration as BoxDecoration).borderRadius, PointerDensity.rowRadius);
        // 当按钮用的拼块仍是胶囊
        await pump(
          tester,
          Tile(button: true, radius: const BorderRadius.all(Radius.circular(20)), onTap: () {}, child: const Text('act')),
        );
        await tester.pumpAndSettle();
        final act = tester.widget<DecoratedBox>(
          find.descendant(of: find.byType(Tile), matching: find.byType(DecoratedBox)).first,
        );
        expect((act.decoration as BoxDecoration).borderRadius, PointerDensity.radius);
        await pump(tester, SearchBox(controller: TextEditingController(), hint: 'find', onChanged: (_) {}, dense: true));
        final field = tester.widget<TextField>(find.byType(TextField));
        expect((field.decoration!.border! as OutlineInputBorder).borderRadius, PointerDensity.rowRadius);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('鼠标的平台：行和按钮用箭头光标，文字链接式的动作才用手形；行在鼠标停着时不整体变淡', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pump(
          tester,
          Column(
            children: [
              Tile(key: const ValueKey('row'), radius: const BorderRadius.all(Radius.circular(8)), onTap: () {}, child: const Text('row')),
              Pressable(key: const ValueKey('link'), link: true, onTap: () {}, child: const Text('retry')),
            ],
          ),
        );
        MouseCursor cursorOf(String key) => tester
            .widget<FocusableActionDetector>(
              find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(FocusableActionDetector)),
            )
            .mouseCursor;
        expect(cursorOf('row'), SystemMouseCursors.basic);
        expect(cursorOf('link'), SystemMouseCursors.click);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(find.text('row')));
        await tester.pumpAndSettle();
        final dim = tester.widget<Opacity>(
          find.descendant(of: find.byKey(const ValueKey('row')), matching: find.byType(Opacity)).first,
        );
        expect(dim.opacity, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('实心深蓝的胶囊：键盘焦点框用它上面的字色（和底同色的框看不见）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        late AppTone tone;
        await pump(
          tester,
          Builder(
            builder: (context) {
              tone = AppTone.of(context);
              return Capsule(size: CapsuleSize.header, grow: false, color: tone.sel, autofocus: true, onTap: () {}, child: const Text('ok'));
            },
          ),
        );
        await tester.pump();
        // 用键盘把焦点放上去：框真的画出来了，颜色是它上面的字色
        FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
        await tester.pumpAndSettle();
        final box = tester
            .widgetList<DecoratedBox>(find.descendant(of: find.byType(Capsule), matching: find.byType(DecoratedBox)))
            .map((b) => b.decoration)
            .whereType<BoxDecoration>()
            // 里面那一圈（外面另有一圈深蓝，画在外侧）
            .firstWhere((d) => d.border is Border && (d.border! as Border).top.strokeAlign == BorderSide.strokeAlignInside);
        expect((box.border! as Border).top.color, tone.onSel);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('鼠标的平台：没测过延迟的行不画信号格和「--」（读屏仍读未测速）；测过的照常画，列仍然对齐', (tester) async {
      Widget row(String name, {required bool tested, int delay = 0}) => ProxyTile(
        key: ValueKey(name),
        name: name,
        delay: delay,
        tested: tested,
        radius: const BorderRadius.all(Radius.circular(8)),
        dense: true,
        onTap: () {},
      );
      await pump(tester, Column(children: [row('none', tested: false), row('ok', tested: true, delay: 120)]));
      final none = find.byKey(const ValueKey('none'));
      final ok = find.byKey(const ValueKey('ok'));
      expect(find.descendant(of: none, matching: find.byType(LatencySignal)), findsNothing);
      expect(find.descendant(of: none, matching: find.byType(LatencyText)), findsNothing);
      expect(find.descendant(of: ok, matching: find.byType(LatencySignal)), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('none.*未测速')), findsOneWidget);
      // 名字的宽度两行一样：空着的那一栏仍占着位置
      double nameWidth(Finder f) => tester.getRect(find.descendant(of: f, matching: find.byType(RichText)).first).width;
      expect(nameWidth(none), nameWidth(ok));
    });

    testWidgets('鼠标的平台、深色：拼块的底（真正的按钮、鼠标停着的）用内容面上分得开的填充色，不用面板色', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 700);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  Tile(
                    key: const ValueKey('solid'),
                    radius: BorderRadius.zero,
                    color: AppTone.of(context).card,
                    solid: true,
                    onTap: () {},
                    child: const Text('当前订阅'),
                  ),
                  Tile(key: const ValueKey('flat'), radius: BorderRadius.zero, onTap: () {}, child: const Text('一行')),
                ],
              ),
            ),
          ),
        ),
      );
      Color fill(String key) => tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DecoratedBox)))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color != null)
          .color!;
      final tone = AppTone.of(tester.element(find.byKey(const ValueKey('solid'))));
      expect(DesktopLook.fill(tone), isNot(tone.card));
      expect(fill('solid'), DesktopLook.fill(tone));
      expect(fill('flat').a, 0);
      await hover(tester, find.byKey(const ValueKey('flat')));
      expect(fill('flat'), DesktopLook.fill(tone));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('鼠标的平台：键盘焦点落在选中的一行上，焦点框是深蓝的（这一行的底是淡的）', (tester) async {
      await pump(tester, tile(dense: true, selected: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final tone = AppTone.of(tester.element(find.byType(ProxyTile)));
      final ring = tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byType(ProxyTile), matching: find.byType(DecoratedBox)))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.border != null);
      expect((ring.border! as Border).top.color, tone.sel);
    });

    testWidgets('鼠标的平台：延迟数字前面是三格信号——格数越多越快；超时和没测过的一格都不亮', (tester) async {
      int lit() => tester
          .widgetList<Container>(find.descendant(of: find.byType(LatencySignal), matching: find.byType(Container)))
          .where((c) => c.key is ValueKey<String> && (c.key! as ValueKey<String>).value.startsWith('signal-on'))
          .length;
      Future<int> at(int delay, {bool tested = true}) async {
        await pump(tester, tile(dense: true, delay: delay, tested: tested));
        return lit();
      }
      expect(await at(32), 3);
      expect(await at(LatencyText.fastBelow), 2);
      expect(await at(LatencyText.mediumBelow - 1), 2);
      expect(await at(LatencyText.mediumBelow), 1);
      expect(await at(0), 0);
      expect(await at(80, tested: false), 0);
    });

    testWidgets('鼠标的平台：数字位数不同的两行，信号格在同一条竖线上', (tester) async {
      await pump(tester, Column(children: [tile(dense: true, delay: 32), tile(dense: true, delay: 1238), tile(dense: true, delay: 0)]));
      // 三行都画了信号格，比的才是三行（只画出一格时「同一条竖线」恒成立）
      expect(find.byType(LatencySignal), findsNWidgets(3));
      final xs = tester.widgetList(find.byType(LatencySignal)).map((w) => tester.getTopLeft(find.byWidget(w)).dx).toSet();
      expect(xs, hasLength(1));
    });

    testWidgets('触控的平台：高度不小于 48，有底色，不写类型', (tester) async {
      await pump(tester, tile(dense: false));
      expect(tester.getSize(find.byType(ProxyTile)).height, inInclusiveRange(48, 60));
      expect(fillOf(tester).a, 1);
      expect(find.text('Shadowsocks'), findsNothing);
    });
  });

  test('多列视图：鼠标的平台一列最窄 240，同样宽的窗口排得更多', () {
    expect(proxiesColumnsFor(1000).$1, 3);
    expect(proxiesColumnsFor(1000, dense: true).$1, 4);
    expect(proxiesColumnsFor(400, dense: true).$1, 2, reason: '最少两列');
  });

  group('通用的块、按钮、标题跟着平台换尺寸', () {
    Future<void> on(TargetPlatform platform, Future<void> Function() body) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    Widget parts() => Column(
      children: [
        Tile(radius: BorderRadius.zero, minHeight: 52, onTap: () {}, child: const Text('块')),
        RoundIconButton(icon: Icons.add, tooltip: '添加', onTap: () {}),
        const PageTitle(title: '标题'),
      ],
    );

    testWidgets('Windows：块高 40，圆形按钮可点 36、看得见 30，标题行高 40', (tester) async {
      await on(TargetPlatform.windows, () async {
        expect(pointerExtent(48), 36);
        expect(pointerExtent(52), 40);
        await pump(tester, parts());
        expect(tester.getSize(find.byType(Tile)).height, 40);
        expect(tester.getSize(find.byType(RoundIconButton)), const Size(36, 36));
        expect(
          tester.getSize(find.descendant(of: find.byType(RoundIconButton), matching: find.byType(Container)).first),
          const Size(30, 30),
        );
        expect(tester.getSize(find.byType(PageTitle)).height, 40);
      });
    });

    test('节点页的视图没设过时：电脑上默认单列，手机和平板默认双列', () async {
      SettingsStorage.mockInit();
      await on(TargetPlatform.windows, () async => expect(SettingsStorage().proxiesViewMode, 1));
      await on(TargetPlatform.android, () async => expect(SettingsStorage().proxiesViewMode, 0));
      SettingsStorage().proxiesViewMode = 0;
      await on(TargetPlatform.windows, () async => expect(SettingsStorage().proxiesViewMode, 0, reason: '设过的照设的来'));
    });

    testWidgets('安卓（手机和平板）：不变', (tester) async {
      await on(TargetPlatform.android, () async {
        expect(pointerExtent(48), 48);
        await pump(tester, parts());
        expect(tester.getSize(find.byType(Tile)).height, 52);
        expect(tester.getSize(find.byType(RoundIconButton)), const Size(48, 48));
        expect(tester.getSize(find.byType(PageTitle)).height, 48);
      });
    });
  });

  group('小的高度、原地取消选中、平时没有底色', () {
    Future<void> onWindows(Future<void> Function() body) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await body();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    test('很小的高度不再收，也不报错', () async {
      await onWindows(() async {
        expect(pointerExtent(20), 20);
        expect(pointerExtent(30), 28);
      });
    });

    testWidgets('节点行原地取消选中：立刻换成没选中的样子，不把深蓝垫在透明的行下面', (tester) async {
      Widget row(bool selected) => Column(
        children: [
          SelectionReveal(
            selected: selected,
            instantOff: true,
            builder: (context, on) => ProxyTile(
              name: 'node-a',
              delay: 0,
              tested: false,
              radius: BorderRadius.zero,
              dense: true,
              selected: on,
              onTap: () {},
            ),
          ),
        ],
      );
      await pump(tester, row(true));
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: row(false)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byType(ProxyTile), findsOneWidget, reason: '旧的深蓝样子还垫在下面');
    });

    testWidgets('电脑上的块：平时没有底色，能点的鼠标移上去才有；指定了别的颜色的照画', (tester) async {
      await onWindows(() async {
        await pump(
          tester,
          Builder(
            builder: (context) => Column(
              children: [
                Tile(key: const ValueKey('row'), radius: BorderRadius.zero, onTap: () {}, child: const Text('行')),
                Tile(
                  key: const ValueKey('on'),
                  radius: BorderRadius.zero,
                  color: AppTone.of(context).sel,
                  child: const Text('选中'),
                ),
              ],
            ),
          ),
        );
        Color fill(String key) => tester
            .widgetList<DecoratedBox>(
              find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(DecoratedBox)),
            )
            .map((b) => b.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((d) => d.color != null)
            .color!;
        final tone = AppTone.of(tester.element(find.byKey(const ValueKey('row'))));
        expect(fill('row').a, 0);
        expect(fill('on'), tone.sel);
        final mouse = await hover(tester, find.byKey(const ValueKey('row')));
        expect(fill('row'), tone.card);
        await mouse.moveTo(const Offset(880, 680));
        await tester.pumpAndSettle();
        expect(fill('row').a, 0, reason: '鼠标移开以后底色撤掉');
      });
    });
  });

  group('键盘焦点和原地取消选中', () {
    testWidgets('电脑上能点的块在「选中色」和「面板色」之间换：键盘焦点留在这一块上', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        var on = false;
        await pump(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              final tone = AppTone.of(context);
              return Column(
                children: [
                  Tile(
                    key: const ValueKey('toggle'),
                    radius: BorderRadius.zero,
                    color: on ? tone.sel : tone.card,
                    selected: on,
                    onTap: () => setState(() => on = !on),
                    child: const Text('级别'),
                  ),
                ],
              );
            },
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final before = FocusManager.instance.primaryFocus;
        expect(before?.context?.findAncestorWidgetOfExactType<Tile>(), isNotNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(on, isTrue);
        expect(FocusManager.instance.primaryFocus, same(before));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('电脑上别的选中块（没单独设置的）原地取消选中：也不把深蓝垫在下面', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        Widget row(bool selected) => Builder(
          builder: (context) => Column(
            children: [
              SelectionReveal(
                selected: selected,
                builder: (context, on) => Tile(
                  radius: BorderRadius.zero,
                  color: on ? AppTone.of(context).sel : AppTone.of(context).card,
                  onTap: () {},
                  child: const Text('级别'),
                ),
              ),
            ],
          ),
        );
        await pump(tester, row(true));
        await tester.pumpWidget(
          MaterialApp(
            theme: lightTheme,
            locale: const Locale('zh'),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            home: Scaffold(body: row(false)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.byType(Tile), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('侧栏里的连接开关', () {
    Widget bar({required bool dense, required ConnectionPhase phase, VoidCallback? onPower}) => Row(
      children: [
        DesktopSidebar(
          index: 0,
          onDestination: (_) {},
          phase: phase,
          hasSubscription: true,
          onPower: onPower ?? () {},
          dense: dense,
        ),
        const Expanded(child: SizedBox()),
      ],
    );

    testWidgets('鼠标的平台：是一个开关，不是手机上那颗大电源键；点它就是连接或断开', (tester) async {
      var taps = 0;
      await pump(tester, bar(dense: true, phase: ConnectionPhase.idle, onPower: () => taps++));
      expect(find.byType(PowerButton), findsNothing);
      final toggle = find.byType(ConnectSwitch);
      expect(toggle, findsOneWidget);
      // 是开关的大小，不是 56 的圆键
      expect(tester.getSize(find.byKey(const ValueKey('connect-switch-track'))).height, lessThanOrEqualTo(30));
      await tester.tap(toggle);
      expect(taps, 1);
      // 读屏：说得出它是开关、现在关着
      final semantics = tester.getSemantics(toggle);
      expect(semantics.flagsCollection.isToggled, Tristate.isFalse);
    });

    testWidgets('鼠标的平台：连上以后开关是开着的', (tester) async {
      await pump(tester, bar(dense: true, phase: ConnectionPhase.connected));
      expect(tester.getSemantics(find.byType(ConnectSwitch)).flagsCollection.isToggled, Tristate.isTrue);
    });

    testWidgets('触控的平台：还是电源键', (tester) async {
      await pump(tester, bar(dense: false, phase: ConnectionPhase.idle));
      expect(find.byType(PowerButton), findsOneWidget);
      expect(find.byType(ConnectSwitch), findsNothing);
    });
  });

  group('窗口没有独立标题栏时的侧栏', () {
    Widget bar({required bool inset}) => Row(
      children: [
        DesktopSidebar(
          index: 0,
          onDestination: (_) {},
          phase: ConnectionPhase.idle,
          hasSubscription: true,
          onPower: () {},
          dense: true,
          titleBarInset: inset,
        ),
        const Expanded(child: SizedBox()),
      ],
    );

    testWidgets('最上面一条给窗口的三个按钮让位：不写应用名，这一条能拖动窗口；导航项在它下面', (tester) async {
      await pump(tester, bar(inset: true));
      expect(find.text('Clash Sing'), findsNothing);
      final strip = find.byType(DragToMoveArea);
      expect(strip, findsOneWidget);
      expect(tester.getRect(strip).height, greaterThanOrEqualTo(28));
      expect(
        tester.getRect(find.byKey(const ValueKey('slide-grid-item-0'))).top,
        greaterThanOrEqualTo(tester.getRect(strip).bottom),
      );
    });

    testWidgets('有系统标题栏时：侧栏顶上写应用名，没有拖动条', (tester) async {
      await pump(tester, bar(inset: false));
      expect(find.text('Clash Sing'), findsOneWidget);
      expect(find.byType(DragToMoveArea), findsNothing);
    });
  });

  group('连接开关的各种状态', () {
    Widget lone(ConnectionPhase phase, VoidCallback onTap) => MaterialApp(
      theme: lightTheme,
      locale: const Locale('zh'),
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: Center(child: ConnectSwitch(phase: phase, onTap: onTap))),
    );

    testWidgets('正在连接：能点（取消这一次连接），读屏名称是「取消连接」', (tester) async {
      var taps = 0;
      // 滑块上那一圈一直在转：不能等它停，直接建好看一帧
      await tester.pumpWidget(lone(ConnectionPhase.connecting, () => taps++));
      await tester.pump();
      await tester.tap(find.byType(ConnectSwitch));
      expect(taps, 1);
      final node = tester.getSemantics(find.byType(ConnectSwitch));
      expect(node.flagsCollection.isEnabled, Tristate.isTrue);
      expect(node.label, '取消连接');
    });

    testWidgets('正在断开：点了没有反应，读屏说它现在不可用', (tester) async {
      var taps = 0;
      await tester.pumpWidget(lone(ConnectionPhase.disconnecting, () => taps++));
      await tester.pump();
      await tester.tap(find.byType(ConnectSwitch));
      expect(taps, 0);
      expect(tester.getSemantics(find.byType(ConnectSwitch)).flagsCollection.isEnabled, Tristate.isFalse);
    });

    testWidgets('没有订阅：读屏名称是「添加订阅」，不是「连接」；仍然能点', (tester) async {
      var taps = 0;
      await pump(
        tester,
        Center(child: ConnectSwitch(phase: ConnectionPhase.idle, enabled: false, onTap: () => taps++)),
      );
      expect(tester.getSemantics(find.byType(ConnectSwitch)).label, '添加订阅');
      // 不靠整体变淡来表示（变淡以后轨道看不清）：滑块上画一个加号
      expect(find.descendant(of: find.byType(ConnectSwitch), matching: find.byType(Opacity)), findsNothing);
      final plus = find.descendant(of: find.byType(ConnectSwitch), matching: find.byIcon(CsIcons.add));
      expect(tester.widget<Icon>(plus).color, AppTone.brand);
      await tester.tap(find.byType(ConnectSwitch));
      expect(taps, 1);
    });

    testWidgets('连接失败：滑块上画一个报警红的「!」，不只靠轨道颜色和没连接分开；没连接时没有', (tester) async {
      final mark = find.descendant(of: find.byType(ConnectSwitch), matching: find.byKey(const ValueKey('connect-switch-failed')));
      // 滑块关着时两种主题都是白的：「!」在白底上要看得清（深色主题的报警红是浅色，不能直接用）
      double contrastOnWhite(Color c) => 1.05 / (c.computeLuminance() + 0.05);
      for (final theme in [lightTheme, darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            locale: const Locale('zh'),
            localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            home: Center(child: ConnectSwitch(phase: ConnectionPhase.failed, onTap: () {})),
          ),
        );
        await tester.pumpAndSettle();
        expect(mark, findsOneWidget);
        final text = tester.widget<Text>(find.descendant(of: mark, matching: find.byType(Text)));
        expect(text.data, '!');
        expect(contrastOnWhite(text.style!.color!), greaterThanOrEqualTo(4.5), reason: '${theme.brightness}');
      }
      await pump(tester, Center(child: ConnectSwitch(phase: ConnectionPhase.idle, onTap: () {})));
      expect(mark, findsNothing);
    });

    testWidgets('键盘聚焦时有看得见的焦点框；回车触发', (tester) async {
      var taps = 0;
      await pump(tester, Center(child: ConnectSwitch(phase: ConnectionPhase.idle, onTap: () => taps++)));
      expect(find.byKey(const ValueKey('connect-switch-focus')), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(const ValueKey('connect-switch-focus')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('被提示（没连接时点了节点）：开关鼓一下', (tester) async {
      await pump(tester, Center(child: ConnectSwitch(phase: ConnectionPhase.idle, onTap: () {})));
      double scale() => tester
          .widget<ScaleTransition>(find.descendant(of: find.byType(ConnectSwitch), matching: find.byType(ScaleTransition)))
          .scale
          .value;
      expect(scale(), 1);
      powerNudge.fire();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(scale(), greaterThan(1));
      await tester.pumpAndSettle();
      expect(scale(), 1);
    });
  });

  testWidgets('电脑上真正的按钮（标了 solid 的块）平时也有底色', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(
        tester,
        Column(
          children: [
            Tile(key: const ValueKey('btn'), radius: BorderRadius.zero, solid: true, onTap: () {}, child: const Text('删除')),
          ],
        ),
      );
      final tone = AppTone.of(tester.element(find.byKey(const ValueKey('btn'))));
      final fill = tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byKey(const ValueKey('btn')), matching: find.byType(DecoratedBox)))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color != null)
          .color;
      expect(fill, tone.card);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('一行里的控件拿到键盘焦点时，这一行外面有一圈看得见的框（设置页的行用）', (tester) async {
    await pump(
      tester,
      Column(
        children: [
          FocusOutline(
            key: const ValueKey('row'),
            radius: const BorderRadius.all(Radius.circular(18)),
            child: ListTile(title: const Text('应用主题'), onTap: () {}),
          ),
        ],
      ),
    );
    BoxBorder? ring() => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byKey(const ValueKey('row')), matching: find.byType(DecoratedBox)))
        .map((b) => b.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.border)
        .firstWhere((b) => b != null, orElse: () => null);
    expect(ring(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final border = ring();
    expect(border, isNotNull);
    expect((border! as Border).top.width, 2);
  });

  group('桌面的画法', () {
    testWidgets('次要按钮（标题栏那一档的胶囊）在鼠标的平台平时没有底，鼠标移上去才有；读数那一档照旧有底', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pump(
          tester,
          Builder(
            builder: (context) {
              final tone = AppTone.of(context);
              return Row(
                children: [
                  Capsule(
                    key: const ValueKey('btn'),
                    bodyKey: const ValueKey('btn-body'),
                    size: CapsuleSize.header,
                    grow: false,
                    color: tone.card,
                    onTap: () {},
                    child: const Text('测速'),
                  ),
                  Capsule(
                    bodyKey: const ValueKey('chip-body'),
                    size: CapsuleSize.readout,
                    grow: false,
                    color: tone.card,
                    onTap: () {},
                    child: const Text('已隐藏'),
                  ),
                ],
              );
            },
          ),
        );
        Color fill(String key) =>
            ((tester.widget<Container>(find.byKey(ValueKey(key))).decoration! as ShapeDecoration).color)!;
        final tone = AppTone.of(tester.element(find.byKey(const ValueKey('btn'))));
        expect(fill('btn-body').a, 0);
        expect(fill('chip-body'), tone.card);
        await hover(tester, find.byKey(const ValueKey('btn')));
        expect(fill('btn-body').a, greaterThan(0));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('选中的一行上面的小字（类型、三档延迟）对那一行的底，四组色调下都不低于 4.5:1', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
      }
      for (final brightness in Brightness.values) {
        for (final connected in [false, true]) {
          final tone = AppTone.resolve(brightness, connected: connected, desktop: true);
          final fill = Color.alphaBlend(DesktopLook.selectedFill(tone), DesktopLook.sheet(tone, brightness));
          for (final c in [tone.mut, tone.fast, tone.medium, tone.slow]) {
            expect(contrast(c, fill), greaterThanOrEqualTo(4.5), reason: '$brightness 已连接=$connected $c');
          }
        }
      }
    });

    testWidgets('不能点的次要按钮：鼠标移上去也不画底（画了底像是能点）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pump(
          tester,
          Builder(
            builder: (context) => Row(
              children: [
                Capsule(
                  key: const ValueKey('dead'),
                  bodyKey: const ValueKey('dead-body'),
                  size: CapsuleSize.header,
                  grow: false,
                  color: AppTone.of(context).card,
                  onTap: null,
                  child: const Text('保存'),
                ),
              ],
            ),
          ),
        );
        await hover(tester, find.byKey(const ValueKey('dead')));
        final fill = (tester.widget<Container>(find.byKey(const ValueKey('dead-body'))).decoration! as ShapeDecoration).color!;
        expect(fill.a, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('设置页的开关在鼠标的平台和连接开关是同一种画法：关着是实心的灰轨道，没有描边', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pump(tester, const Center(child: CsSwitch(value: false)));
        final deco = tester
            .widgetList<Container>(find.descendant(of: find.byType(CsSwitch), matching: find.byType(Container)))
            .map((c) => c.decoration)
            .whereType<ShapeDecoration>()
            .first;
        expect((deco.shape as StadiumBorder).side, BorderSide.none);
        expect(deco.color!.a, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

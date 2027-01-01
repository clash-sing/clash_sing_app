import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面侧栏：品牌、五个导航项、底部的状态词和电源键。电源键在侧栏里，所以每一页都在。
void main() {
  Future<void> pump(
    WidgetTester tester, {
    int index = 0,
    ConnectionPhase phase = ConnectionPhase.idle,
    bool hasSubscription = true,
    ValueChanged<int>? onDestination,
    VoidCallback? onPower,
    VoidCallback? onLogs,
    bool logsSelected = false,
    Widget? status,
    double height = 700,
    Locale locale = const Locale('zh'),
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(900, height);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        theme: theme ?? lightTheme,
        locale: locale,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Row(
            children: [
              DesktopSidebar(
                index: index,
                onDestination: onDestination ?? (_) {},
                phase: phase,
                hasSubscription: hasSubscription,
                onPower: onPower ?? () {},
                onLogs: onLogs,
                logsSelected: logsSelected,
                status: status,
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );
    // 连接中有一个不停转的进度指示，不能用 pumpAndSettle
    await tester.pump(const Duration(seconds: 1));
  }

  const power = ValueKey('power-button');

  testWidgets('英文界面：订阅那一项写 Subscriptions，和订阅页的标题、按钮同一个词', (tester) async {
    await pump(tester, locale: const Locale('en'));
    expect(find.text('Subscriptions'), findsOneWidget);
    expect(find.text('Profiles'), findsNothing);
  });

  testWidgets('规则那一项：鼠标操作的平台写「规则」，和别的导航项一样是两个字；平板写「附加规则」，和那一页的标题一样', (tester) async {
    final (shown, other) = defaultTargetPlatform == TargetPlatform.android ? ('附加规则', '规则') : ('规则', '附加规则');
    await pump(tester);
    expect(find.text(shown), findsOneWidget);
    expect(find.text(other), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));

  TextStyle? styleOf(WidgetTester tester, Finder text) => tester.renderObject<RenderParagraph>(text).text.style;

  testWidgets('鼠标操作的平台：导航项 15 号，没选中的常规字重，选中的粗体', (tester) async {
    await pump(tester, index: 0);
    expect(styleOf(tester, find.text('主页'))?.fontWeight, FontWeight.w700);
    for (final name in ['节点', '订阅', '规则', '设置']) {
      final style = styleOf(tester, find.text(name));
      expect(style?.fontWeight, FontWeight.w400, reason: name);
      expect(style?.fontSize, 15, reason: name);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('鼠标操作的平台：侧栏宽 232，图标 22，导航项之间拉开（每项 46 高、间隔 4）', (tester) async {
    await pump(tester, index: 0);
    expect(tester.getSize(find.byType(DesktopSidebar)).width, 232);
    expect(tester.widget<Icon>(find.byIcon(CsIcons.public)).size, 22);
    final step = tester.getTopLeft(find.text('订阅')).dy - tester.getTopLeft(find.text('节点')).dy;
    expect(step, 50);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('macOS 的侧栏和 Windows 一样：最上面是标志和应用名，也能拖动窗口', (tester) async {
    await pump(tester, index: 0);
    final name = find.text('Clash Sing');
    expect(name, findsOneWidget);
    expect(find.ancestor(of: name, matching: find.byType(DragToMoveArea)), findsOneWidget);
    expect(tester.getTopLeft(find.text('主页')).dy, greaterThan(tester.getBottomLeft(name).dy));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('五个导航项都带名字；点哪一项就回调哪一项', (tester) async {
    final picked = <int>[];
    await pump(tester, onDestination: picked.add);
    for (final (i, name) in ['主页', '节点', '订阅', '附加规则', '设置'].indexed) {
      expect(find.text(name), findsOneWidget, reason: name);
      await tester.tap(find.text(name));
      await tester.pump(const Duration(milliseconds: 400));
      expect(picked.last, i, reason: name);
    }
  });

  testWidgets('电源键在侧栏里：停在哪一页都有，点一下回调', (tester) async {
    for (var index = 0; index < 5; index++) {
      var taps = 0;
      await pump(tester, index: index, onPower: () => taps++);
      expect(find.byKey(power), findsOneWidget, reason: '第 $index 页');
      await tester.tap(find.byKey(power));
      expect(taps, 1, reason: '第 $index 页');
    }
  });

  testWidgets('状态词跟着连接阶段换', (tester) async {
    for (final (phase, word) in [
      (ConnectionPhase.idle, '未连接'),
      (ConnectionPhase.connecting, '连接中'),
      (ConnectionPhase.connected, '已连接'),
      (ConnectionPhase.failed, '连接失败'),
    ]) {
      await pump(tester, phase: phase);
      expect(find.text(word), findsWidgets, reason: '$phase');
    }
    // 失败后电源键的红色过几秒退回：等它走完
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('窗口很矮：导航项可以滚，电源键仍在窗口里', (tester) async {
    await pump(tester, height: 260);
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(power));
    expect(rect.bottom, lessThanOrEqualTo(260));
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('日志是并排的第六项：给了回调才有；点了回调，不走换页', (tester) async {
    await pump(tester);
    expect(find.text('日志'), findsNothing);
    var opened = 0;
    final picked = <int>[];
    await pump(tester, onLogs: () => opened++, onDestination: picked.add);
    await tester.tap(find.text('日志'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(opened, 1);
    expect(picked, isEmpty);
  });

  testWidgets('日志的图标是一张文档，和附加规则（几条横线加「+」）一眼分得开；选没选中都是它', (tester) async {
    IconData iconOf(String label) => tester
        .widget<Icon>(find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first, matching: find.byType(Icon)))
        .icon!;
    for (final selected in [false, true]) {
      await pump(tester, onLogs: () {}, logsSelected: selected);
      final logs = iconOf('日志');
      expect(logs, Icons.description_outlined, reason: selected ? '选中' : '没选中');
      expect(logs, isNot(iconOf('附加规则')));
    }
  });

  testWidgets('鼠标操作的平台：选中节点时地球不换样子', (tester) async {
    for (final selected in [false, true]) {
      await pump(tester, index: selected ? 1 : 0);
      expect(find.byIcon(CsIcons.public), findsOneWidget, reason: selected ? '选中' : '没选中');
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('节点的地球和手机底栏是同一个，不用经纬线的那个', (tester) async {
    await pump(tester, index: 0);
    expect(find.byIcon(CsIcons.public), findsOneWidget);
    expect(find.byIcon(Icons.language), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('鼠标操作的平台：选中的一项图标不换成实心的，六项一样，只靠底色和字重；平板照旧换成实心的', (tester) async {
    IconData iconOf(String label) => tester
        .widget<Icon>(find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first, matching: find.byType(Icon)))
        .icon!;
    final desktop = defaultTargetPlatform != TargetPlatform.android;
    for (final (i, name) in ['主页', '节点', '订阅', desktop ? '规则' : '附加规则', '设置'].indexed) {
      await pump(tester, index: (i + 1) % 5);
      final plain = iconOf(name);
      await pump(tester, index: i);
      expect(iconOf(name), desktop ? plain : isNot(plain), reason: name);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));

  testWidgets('Windows：标志的中心对着导航图标，应用名的左边对着导航文字', (tester) async {
    await pump(tester);
    final logo = tester.getRect(find.byType(SvgPicture)), title = tester.getRect(find.text('Clash Sing'));
    expect(logo.center.dx, tester.getRect(find.byIcon(CsIcons.public)).center.dx);
    expect(title.left, tester.getRect(find.text('节点')).left);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('浅色主题连上以后：导航放不下时，滚动条在深蓝的外框上看得见', (tester) async {
    await pump(tester, height: 300, theme: appTheme(Brightness.light, connected: true));
    final context = tester.element(find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(SlideGrid)));
    final thumb = ScrollbarTheme.of(context).thumbColor?.resolve({});
    expect(thumb, isNotNull);
    final ground = WindowFrame.colors(Brightness.light, connected: true).first;
    final on = Color.alphaBlend(thumb!, ground).computeLuminance() + 0.05;
    expect(on / (ground.computeLuminance() + 0.05), greaterThanOrEqualTo(2), reason: '$thumb');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final (platform, height, always, shown) in [
    (TargetPlatform.windows, 300.0, false, true),
    (TargetPlatform.windows, 700.0, false, false),
    // Mac 照系统的「显示滚动条」：始终显示时一直画着，不然只在滚动时出现
    (TargetPlatform.macOS, 300.0, false, false),
    (TargetPlatform.macOS, 300.0, true, true),
    (TargetPlatform.macOS, 700.0, true, false),
  ]) {
    testWidgets('导航高 $height${always ? '、系统设成始终显示滚动条' : ''}：不用先滚就${shown ? '看得到' : '没有'}滚动条', (tester) async {
      macScrollbarsAlwaysShown.value = always;
      addTearDown(() => macScrollbarsAlwaysShown.value = false);
      await pump(tester, height: height, theme: appTheme(Brightness.light, connected: false));
      await tester.pump(const Duration(seconds: 2));
      final bar = find.descendant(of: find.byType(DesktopSidebar), matching: find.byWidgetPredicate((w) => w is RawScrollbar));
      final thumb = ScrollbarTheme.of(tester.element(find.byType(SlideGrid))).thumbColor!.resolve({})!;
      final drawn = paints..something((m, args) => m == #drawRRect && isSameColorAs(thumb).matches((args[1] as Paint).color, {}));
      expect(bar, shown ? drawn : isNot(drawn));
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('看着日志时：选中的是日志，原来那一页不标选中', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, index: 2, onLogs: () {}, logsSelected: true);
    expect(tester.getSemantics(find.bySemanticsLabel('日志')), isSemantics(label: '日志', isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('订阅')), isSemantics(label: '订阅', isSelected: false));
    handle.dispose();
  });

  testWidgets('状态读数放在电源键上面', (tester) async {
    await pump(tester, status: const Text('status-here'));
    expect(
      tester.getRect(find.text('status-here')).bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(power)).top),
    );
  });

  testWidgets('读屏：导航项是按钮，选中的那一项标为已选中', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, index: 2);
    expect(tester.getSemantics(find.bySemanticsLabel('订阅')), isSemantics(label: '订阅', isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('节点')), isSemantics(label: '节点', isSelected: false));
    handle.dispose();
  });
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/desktop/split_tunneling_page_desktop.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/mobile/split_tunneling_page_mobile.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/split_tunneling_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel(appMethodChannel);
  var apps = <Map<String, Object>>[];

  setUp(() {
    CsSettingsStorage.mockInit();
    apps = [
      {'appName': '应用A', 'packageName': 'com.example.a', 'firstInstallTime': 1, 'isSystemApp': false},
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getLauncherApps') return apps;
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> openWide(WidgetTester tester, TargetPlatform platform) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    // 宽度不低于宽屏断点：平板横屏、桌面窗口
    tester.view.physicalSize = const Size(desktopBreakpoint + 280, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: const SplitTunnelingPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // 宽屏的分应用代理页只是占位，没有功能；分应用代理只在 Android 上有，宽屏的 Android（平板横屏）
  // 也要用完整的那一页，不能因为转了个方向就少一个功能
  testWidgets('Android 宽屏（平板横屏）：打开的是完整的分应用代理页，不是占位页，应用列表能选', (tester) async {
    await openWide(tester, TargetPlatform.android);
    expect(find.byType(SplitTunnelingPageMobile), findsOneWidget);
    expect(find.byType(SplitTunnelingPageDesktop), findsNothing);
    expect(find.text('Coming soon...'), findsNothing);

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text('白名单')));
    await tester.pumpAndSettle();
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsOneWidget);
    await tester.tap(find.text('应用A'));
    await tester.pumpAndSettle();
    expect(find.text('还没有选应用：现在所有应用都走代理'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // 保存按钮离底边的距离：下面的系统手势条由 SafeArea 让出，宽屏和竖屏一样留 10
  double gapBelowSave(WidgetTester tester) =>
      tester.view.physicalSize.height / tester.view.devicePixelRatio -
      tester.getBottomLeft(find.byKey(const ValueKey('save-split-tunneling'))).dy;

  testWidgets('Android 宽屏：保存按钮下面的留白和竖屏一样（10）', (tester) async {
    await openWide(tester, TargetPlatform.android);
    expect(gapBelowSave(tester), 10);
  });

  group('矮屏（手机横屏、键盘弹出）：顶部那一块跟着列表一起滚动，不溢出', () {
    final save = find.byKey(const ValueKey('save-split-tunneling'));
    final search = find.byType(TextField);
    final title = find.text('分应用代理');
    // 应用列表（竖着滚的那一个；搜索框里另有一个横着滚的）
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    double pixels(WidgetTester tester) => tester.state<ScrollableState>(list).position.pixels;
    // 看得见、点得到的应用（不含搜索框里的提示文字）
    final visibleApps = find.byWidgetPredicate((w) => w is Text && RegExp(r'^应用\d\d$').hasMatch(w.data ?? '')).hitTestable();

    // 这一项应用露出来了：点得到，名字整行在搜索框下面、保存按钮上面（没被搜索框盖住，也没被保存按钮挡住）
    void expectAppShown(WidgetTester tester, String name) {
      // 只找列表里的名字，不算搜索框里输入的同一串字
      final app = find.byWidgetPredicate((w) => w is Text && w.data == name);
      expect(app.hitTestable(), findsOneWidget, reason: '$name 点不到（被盖住或在屏幕外）');
      final rect = tester.getRect(app);
      expect(rect.top, greaterThanOrEqualTo(tester.getRect(search).bottom), reason: '$name 被搜索框盖住');
      expect(rect.bottom, lessThanOrEqualTo(tester.getTopLeft(save).dy), reason: '$name 被保存按钮挡住');
    }

    Future<void> openAt(
      WidgetTester tester,
      Size size, {
      TargetPlatform platform = TargetPlatform.android,
      TextScaler? textScaler,
      int count = 20,
    }) async {
      apps = [
        for (var i = 0; i < count; i++)
          {'appName': '应用${i.toString().padLeft(2, '0')}', 'packageName': 'com.example.app$i', 'firstInstallTime': i, 'isSystemApp': false},
      ];
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          builder: textScaler == null
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
          home: const SplitTunnelingPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text('白名单')));
      await tester.pumpAndSettle();
    }

    for (final size in [const Size(915, 412), const Size(700, 360)]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()} 点搜索、键盘弹出：不溢出，搜索框和搜到的第一项在键盘和保存按钮上面', (tester) async {
        await openAt(tester, size);
        expect(tester.takeException(), isNull, reason: '没弹键盘就已经溢出');

        await tester.tap(search);
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 200);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '键盘弹出后溢出');

        final field = tester.getRect(search);
        final saveTop = tester.getTopLeft(save).dy;
        expect(field.top, greaterThanOrEqualTo(0), reason: '搜索框被推出屏幕上沿');
        expect(field.bottom, lessThanOrEqualTo(saveTop), reason: '搜索框被保存按钮挡住');
        expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(size.height - 200), reason: '保存按钮被键盘盖住');
        expect(tester.getTopLeft(find.text('应用00')).dy, lessThan(saveTop), reason: '搜到的第一项没露出来');
        expectAppShown(tester, '应用00');
        // 键盘弹出、页面换排法以后，焦点还在搜索框里，输入法还连着（键盘不会自己收起）
        expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);

        await tester.enterText(search, '应用1');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(search).bottom, lessThanOrEqualTo(tester.getTopLeft(save).dy));
        expectAppShown(tester, '应用10');
      });
    }

    testWidgets('700×360 没有键盘：往上滑时顶部那一块跟着走，下面的应用能滑出来', (tester) async {
      await openAt(tester, const Size(700, 360));
      expect(tester.takeException(), isNull);
      final before = tester.getTopLeft(title).dy;
      await tester.drag(find.text('应用00'), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(before), reason: '顶部那一块没跟着滚');
    });

    testWidgets('390×844 竖屏：顶部那一块固定，只有列表滚动（标题和搜索框不动）', (tester) async {
      await openAt(tester, const Size(390, 844));
      expect(tester.takeException(), isNull);
      final titleBefore = tester.getTopLeft(title);
      final searchBefore = tester.getRect(search);
      final firstBefore = tester.getTopLeft(find.text('应用00')).dy;
      await tester.drag(find.text('应用02'), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(find.text('应用00').hitTestable(), findsNothing, reason: '列表没有滚动（第一项还在原处：$firstBefore）');
      expect(tester.getTopLeft(title), titleBefore);
      expect(tester.getRect(search), searchBefore);
    });

    testWidgets('390×844 竖屏点搜索、键盘弹出：顶部那一块仍然固定，不溢出', (tester) async {
      await openAt(tester, const Size(390, 844));
      final titleBefore = tester.getTopLeft(title);
      final searchBefore = tester.getRect(search);
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(title), titleBefore);
      expect(tester.getRect(search), searchBefore);
    });

    // 小屏竖屏：没有键盘时顶部那一块固定；键盘弹出后放不下，换成整页一起滚
    testWidgets('360×640 竖屏点搜索、键盘弹出后换成整页一起滚：焦点和输入留着，搜索框在键盘和保存按钮上面', (tester) async {
      await openAt(tester, const Size(360, 640));
      final titleBefore = tester.getTopLeft(title);
      await tester.tap(search);
      await tester.pump();
      await tester.enterText(search, '应用');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title), titleBefore, reason: '还没弹键盘时顶部那一块应该固定');

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue, reason: '换排法以后搜索框丢了焦点，键盘会收起');
      expect(editable.controller.text, '应用');
      expect(tester.testTextInput.isVisible, isTrue, reason: '换排法以后输入法断开了');
      // 标题滚出去了；高度够时「已选、全选、清空」那一行留在搜索框上面（全选配合搜索用）
      expect(tester.getTopLeft(title).dy, lessThan(0));
      expect(tester.getRect(find.text('全选')).top, greaterThanOrEqualTo(0), reason: '全选被滚出去了');
      expect(tester.getRect(find.text('全选')).bottom, lessThanOrEqualTo(tester.getRect(search).top));
      final saveTop = tester.getTopLeft(save).dy;
      expect(tester.getRect(search).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(saveTop));
      expect(tester.getTopLeft(find.text('应用00')).dy, lessThan(saveTop));
      expectAppShown(tester, '应用00');

      // 键盘收起：高度够了，回到顶部那一块固定的排法
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(title), titleBefore);
    });

    testWidgets('915×412 键盘开着往下滚、勾一个应用，再收起键盘（焦点还在）：停在原处，不被拉回搜索框', (tester) async {
      await openAt(tester, const Size(915, 412));
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      await tester.drag(visibleApps.first, const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(visibleApps.first);
      await tester.pumpAndSettle();
      final before = pixels(tester);
      expect(before, greaterThan(0));
      // 接着打字（每个应用都还在结果里）：光标在钉住的搜索框里本来就看得见，列表不被拉回去
      await tester.enterText(search, '应用');
      await tester.pumpAndSettle();
      expect(pixels(tester), before, reason: '打字时列表被拉回搜索框原来的位置');

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(pixels(tester), before, reason: '正文变高时又对齐了一次搜索框');
    });

    // 搜到的变少时内容变短，滚动位置被夹到新的最大值；结果恢复后要重新对齐，不能停在被夹住的地方
    Future<void> searchWithKeyboard(WidgetTester tester) async {
      await openAt(tester, const Size(700, 360));
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expectAppShown(tester, '应用00');
    }

    // 搜不到时内容变短，滚动位置被框架夹到新的末尾；结果恢复以后停在那里，不自动滚回对齐的位置
    testWidgets('700×360 搜不到再清空：不自动滚，搜索框和第一项仍看得见', (tester) async {
      await searchWithKeyboard(tester);
      final aligned = pixels(tester);
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('没有找到应用'), findsOneWidget);
      expect(pixels(tester), lessThan(aligned), reason: '搜不到时滚动位置应该被夹到内容末尾');
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 打字时框架为露出光标会稍微滚一点；这里只断言没有被拉回对齐的位置
      expect(pixels(tester), lessThan(aligned), reason: '结果变多时页面被拉回对齐的位置');
      final saveTop = tester.getTopLeft(save).dy;
      expect(tester.getRect(search).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(saveTop));
      expect(find.text('应用00').hitTestable(), findsOneWidget, reason: '第一项看不见');
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
    });

    // 系统字号小于 1 倍时一行应用仍然最矮 56（不跟着缩小）：按 56 算放不放得下两行
    testWidgets('字号 0.85 倍、正文只比顶部那一块多出不到两行应用：用矮屏的排法，往上滑时顶部那一块跟着走', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 0.85;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openAt(tester, const Size(390, 844));
      final body = tester.getRect(find.byType(CustomScrollView));
      final bar = 844 - body.height;
      // 顶部那一块（含搜索框）的高度：第一项应用的上沿
      final first = tester.getRect(find.byKey(const ValueKey('com.example.app0')));
      final head = first.top - body.top;
      expect(first.height, 56, reason: '字号缩小时一行应用应该仍是 56');
      // 两行应用加间隔加列表底边留白是 56 + 4 + 56 + 12 = 128：正文比顶部那一块多 117，第二行放不下
      tester.view.physicalSize = Size(390, (bar + head + 117).roundToDouble());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(CustomScrollView)).height - head,
        lessThan(2 * first.height + Tiles.gap + 12),
        reason: '构造的正文放得下两行应用，测的不是放不下的边界',
      );
      final before = tester.getTopLeft(title).dy;
      await tester.drag(find.text('应用00'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(before), reason: '放不下两整行应用时顶部那一块仍然钉住');
    });

    // 正文的高度变了以后，滚动在那一帧画完后才发出 ScrollMetricsNotification；对齐要在紧接着的下一帧画出来，
    // 不能再等一帧（中间那一帧能看到一次跳动）
    testWidgets('700×360 键盘弹出：下一帧就画在对齐的位置，不多等一帧', (tester) async {
      await openAt(tester, const Size(700, 360));
      await tester.tap(search);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pump(); // 这一帧按新的高度排版，画完后发出通知
      await tester.pump(); // 下一帧
      final field = tester.getRect(search);
      final first = tester.getRect(find.text('应用00'));
      await tester.pumpAndSettle();
      expect(field, tester.getRect(search), reason: '对齐晚了一帧以上');
      expect(first, tester.getRect(find.text('应用00')), reason: '对齐晚了一帧以上');
      expectAppShown(tester, '应用00');
    });

    // 键盘开着、搜索框已经对齐；先往回滚一点（看上面的），再在列表上按下手指
    Future<double> alignedThenScrolledBack(WidgetTester tester) async {
      await openAt(tester, const Size(360, 640));
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final aligned = pixels(tester);
      tester.state<ScrollableState>(list).position.jumpTo(aligned - 30);
      await tester.pumpAndSettle();
      return aligned;
    }

    testWidgets('360×640 键盘开着、手指按在列表上不动时正文又变矮（候选条出现）：不跳，抬起手指以后再对齐', (tester) async {
      final aligned = await alignedThenScrolledBack(tester);
      final before = pixels(tester);
      final gesture = await tester.startGesture(tester.getCenter(visibleApps.first));
      await tester.pump();
      // 手指按着不动，正文又矮了 40（输入法的候选条）
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pump();
      await tester.pump();
      expect(pixels(tester), before, reason: '手指按着时页面跳了');
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      // 手指抬起、没有滚过：补上这次对齐（正文变矮了，对齐的位置不比原来靠前）
      expect(pixels(tester), greaterThanOrEqualTo(aligned), reason: '抬起手指以后没有补上推迟的那一次对齐');
    });

    testWidgets('360×640 键盘开着、手指正拖着列表时正文又变矮：拖动不被打断，松手以后不把页面拉回去', (tester) async {
      await alignedThenScrolledBack(tester);
      // 按住一项往下拖（往回看），拖动已经开始；搜索框仍整个看得见
      final gesture = await tester.startGesture(tester.getCenter(visibleApps.first));
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump();
      }
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(tester.getTopLeft(save).dy), reason: '搜索框应该仍看得见');
      final during = pixels(tester);
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(pixels(tester), during - 20, reason: '正文变矮时的对齐打断了拖动，列表不再跟着手指');
      // 停一会儿再松手（没有甩出去的速度），滚动停在手指放开的地方
      await tester.pump(const Duration(milliseconds: 500));
      final released = pixels(tester);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(pixels(tester), released, reason: '用户自己滚过以后，推迟的对齐又把页面拉了回去');
    });

    testWidgets('300×600 键盘弹出、对齐以后清空已选（说明变成两行、应用数不变）：不重新对齐', (tester) async {
      await openAt(tester, const Size(300, 600));
      final grid = find.byKey(const ValueKey('split-mode'));
      double note() => tester.getRect(search).top - tester.getRect(grid).bottom;
      // 还没选应用时说明长，胶囊换到下一行；选了一个以后说明短，放在一行
      final tall = note();
      await tester.tap(find.text('应用00'));
      await tester.pumpAndSettle();
      final short = note();
      expect(tall, greaterThan(short));
      final tail = tester.getRect(search).height + 4;
      final viewport0 = tester.getRect(find.byType(CustomScrollView)).height;
      // 键盘的高度：说明短时正文放得下「说明 + 搜索框 + 一行应用（56，间隔 4）」，对齐时露出说明；说明变长以后放不下
      final inset = viewport0 - (tail + tall + 56);
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(CustomScrollView)).height;
      expect(viewport - tail - short, greaterThanOrEqualTo(60), reason: '测不到要测的情形');
      expect(viewport - tail - tall, lessThan(60), reason: '测不到要测的情形');
      expect(tester.getRect(find.text('全选')).bottom, lessThanOrEqualTo(tester.getRect(search).top));
      expect(tester.getRect(find.text('全选')).top, greaterThanOrEqualTo(0), reason: '对齐时应该露出说明那一行');
      final before = pixels(tester);

      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(note(), tall, reason: '说明没有变高，测不到要测的情形');
      expect(pixels(tester), before, reason: '说明区变高、应用数不变时又对齐了一次');
    });

    // 键盘弹出是一段动画：正文分好几帧变矮，每一帧都可能要对齐。用户在中途自己滚过（含拖过顶端）以后，后面几帧不再对齐
    testWidgets('360×640 键盘弹出的动画中途按住列表拖回顶端（拖过头），再松手：不被拉回对齐的位置', (tester) async {
      await openAt(tester, const Size(360, 640));
      await tester.tap(search);
      await tester.pumpAndSettle();
      // 前几帧：正文变矮、换成矮屏的排法并对齐
      for (final inset in [100.0, 200.0, 240.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump();
      }
      expect(pixels(tester), greaterThan(0), reason: '测不到要测的情形：动画中途还没换成矮屏的排法');
      // 按住列表往下拖，拖到顶端以后接着拖；键盘还在一帧一帧升起
      final gesture = await tester.startGesture(tester.getCenter(visibleApps.first));
      var inset = 240.0;
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, 30));
        if (inset < 300) inset += 10;
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pump();
      }
      expect(pixels(tester), 0, reason: '测不到要测的情形：没有拖到顶端');
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(pixels(tester), 0, reason: '用户在键盘动画中途拖回顶端，松手后又被拉回对齐的位置');
    });

    // 键盘弹出时输入框自己也会为露出光标滚一下列表；那不算用户滚过，后面正文变矮时仍要对齐
    testWidgets('700×360 键盘一下子弹出和分多帧弹出：停在同一个对齐的位置', (tester) async {
      await searchWithKeyboard(tester);
      final once = pixels(tester);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      tester.state<ScrollableState>(list).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pump();
      for (var i = 1; i <= 12; i++) {
        tester.view.viewInsets = FakeViewPadding(bottom: 200 * i / 12);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(pixels(tester), once, reason: '两种弹出方式停的位置不同');
      expectAppShown(tester, '应用00');
    });

    // 说明那一行变高（白名单里选中的从 1 个变成 0 个，窄屏上长说明折成两行）会让页面换成矮屏的排法；
    // 正文没有变矮，这次换排法不对齐
    testWidgets('300 宽、键盘开着、正文刚够钉住顶部：取消勾选唯一选中的一项（说明变成两行）：不滚动，标题仍看得见', (tester) async {
      await openAt(tester, const Size(300, 600));
      final grid = find.byKey(const ValueKey('split-mode'));
      double note() => tester.getRect(search).top - tester.getRect(grid).bottom;
      final tall = note();
      await tester.tap(find.text('应用00'));
      await tester.pumpAndSettle();
      final short = note();
      expect(tall - short, greaterThan(8), reason: '测不到要测的情形：说明没有变高');
      final body = tester.getRect(find.byType(CustomScrollView));
      final head = tester.getRect(find.byKey(const ValueKey('com.example.app0'))).top - body.top;
      // 键盘的高度：说明短时正文比顶部那一块（含搜索框）多出两行应用加间隔加底边留白（128）再多 4，刚够钉住；说明变长以后不够
      final inset = body.height - (head + 128 + 4);
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      expect(pixels(tester), 0);
      final titleBefore = tester.getTopLeft(title);
      expect(titleBefore.dy, greaterThanOrEqualTo(0));

      await tester.tap(find.text('应用00'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      expect(note(), tall, reason: '测不到要测的情形：说明没有变高');
      expect(pixels(tester), 0, reason: '说明变高、换成矮屏的排法时页面滚动了');
      expect(tester.getTopLeft(title), titleBefore, reason: '标题被滚走了');
      // 确认已经换成矮屏的排法：往上滑时标题跟着走
      await tester.drag(find.text('应用01'), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(titleBefore.dy), reason: '测不到要测的情形：没有换成矮屏的排法');
    });

    // Android 14 起系统字号是非线性放大：小字放大得多、大字放大得少。按 scale(56) 估一行会偏小
    testWidgets('非线性字号（小字放大一倍）、正文只比顶部那一块多出不到两行应用：用矮屏的排法', (tester) async {
      const scaler = _NonLinearScaler();
      await openAt(tester, const Size(390, 844), textScaler: scaler);
      final body = tester.getRect(find.byType(CustomScrollView));
      final bar = 844 - body.height;
      final first = tester.getRect(find.byKey(const ValueKey('com.example.app0')));
      final head = first.top - body.top;
      final row = first.height;
      expect(row, greaterThan(scaler.scale(56)), reason: '这个字号下一行应用应该比 scale(56) 高');
      // 两行应用加间隔加列表底边留白，少 3：第二行放不下
      tester.view.physicalSize = Size(390, (bar + head + 2 * row + Tiles.gap + 12 - 3).roundToDouble());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(CustomScrollView)).height - head,
        lessThan(2 * row + Tiles.gap + 12),
        reason: '构造的正文放得下两行应用，测的不是放不下的边界',
      );
      final before = tester.getTopLeft(title).dy;
      await tester.drag(find.text('应用00'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(before), reason: '放不下两整行应用时顶部那一块仍然钉住');
    });

    // iOS 上点状态栏回到顶部：系统发 handleScrollToTop，Scaffold 让页面的 PrimaryScrollController 回到顶部
    testWidgets('iOS 竖屏：点状态栏，应用列表回到顶部', (tester) async {
      // 状态栏的高度：Scaffold 只在状态栏那一条点得到自己时才处理
      tester.view.padding = const FakeViewPadding(top: 40);
      await openAt(tester, const Size(390, 844), platform: TargetPlatform.iOS);
      tester.state<ScrollableState>(list).position.jumpTo(300);
      await tester.pumpAndSettle();
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.statusBar.name,
        SystemChannels.statusBar.codec.encodeMethodCall(const MethodCall('handleScrollToTop')),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(pixels(tester), 0, reason: '点状态栏没有回到顶部');
    });

    testWidgets('390×700 竖屏先滚列表，再点搜索、键盘弹出（换成整页一起滚）：列表停在原处', (tester) async {
      await openAt(tester, const Size(390, 700));
      await tester.drag(find.text('应用03'), const Offset(0, -300));
      await tester.pumpAndSettle();
      final before = pixels(tester);
      final item = find.text(tester.widget<Text>(visibleApps.first).data!);
      final itemTop = tester.getTopLeft(item).dy;

      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(pixels(tester), before, reason: '换排法以后滚动位置变了');
      expect(tester.getTopLeft(item).dy, itemTop, reason: '换排法以后列表跳了');
      expect(tester.getRect(search).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(itemTop));
      expectAppShown(tester, tester.widget<Text>(item).data!);
    });

    // 整页一个滚动、视口里含钉住的部分：翻页的距离只按钉住部分下面露出列表的那一截算，
    // 连续翻页时没有整行应用被跳过（翻页前最后一行的下一行，翻页后至少露出一部分）
    group('键盘翻页（PageDown / PageUp）', () {
      const count = 40;
      final body = find.byType(CustomScrollView);
      String name(int i) => '应用${i.toString().padLeft(2, '0')}';
      Rect? rowRect(WidgetTester tester, int i) {
        final row = find.byKey(ValueKey('com.example.app$i'), skipOffstage: false);
        return row.evaluate().isEmpty ? null : tester.getRect(row);
      }

      // 可见区：搜索框下沿到正文下沿
      (double, double) shownRange(WidgetTester tester) =>
          (tester.getRect(search).bottom, tester.getRect(body).bottom);
      bool overlaps(WidgetTester tester, int i) {
        final r = rowRect(tester, i);
        final (top, bottom) = shownRange(tester);
        return r != null && r.bottom > top && r.top < bottom;
      }

      // 可见区里整行露出来的应用
      List<int> fullyShown(WidgetTester tester) {
        final (top, bottom) = shownRange(tester);
        return [
          for (var i = 0; i < count; i++)
            if (rowRect(tester, i) case final r? when r.top >= top && r.bottom <= bottom) i,
        ];
      }

      // 键盘焦点放到这一项应用上（和 Tab 移过去一样，是这一行自己的焦点）
      Future<void> focusApp(WidgetTester tester, int i) async {
        final node = Focus.of(tester.element(find.text(name(i))));
        node.requestFocus();
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, node, reason: '焦点没放到 ${name(i)} 上');
      }

      // 每次翻页前把焦点放到可见区里第一个整行露出的应用上（和用方向键移过去一样）：焦点所在的应用滚出去、
      // 被列表回收以后，焦点回到路由的焦点范围，不再在列表里
      Future<void> pageThrough(WidgetTester tester, LogicalKeyboardKey key, int pages) async {
        final down = key == LogicalKeyboardKey.pageDown;
        for (var p = 0; p < pages; p++) {
          final rows = fullyShown(tester);
          expect(rows, isNotEmpty, reason: '可见区里没有整行露出的应用');
          await focusApp(tester, rows.first);
          final next = down ? rows.last + 1 : rows.first - 1;
          expect(next, inInclusiveRange(0, count - 1), reason: '应用不够连续翻 $pages 页');
          final before = pixels(tester);
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(pixels(tester), isNot(before), reason: '按 ${down ? 'PageDown' : 'PageUp'} 没有滚动');
          expect(overlaps(tester, next), isTrue, reason: '${down ? 'PageDown' : 'PageUp'} 跳过了 ${name(next)}');
        }
      }

      testWidgets('360×800 顶部钉住：焦点在列表里，连按 PageDown 不跳过整行应用', (tester) async {
        await openAt(tester, const Size(360, 800), count: count);
        final titleBefore = tester.getTopLeft(title);
        await pageThrough(tester, LogicalKeyboardKey.pageDown, 3);
        expect(tester.getTopLeft(title), titleBefore, reason: '测的不是钉住的排法');
      });

      testWidgets('360×800 顶部钉住：从列表末尾连按 PageUp 不跳过整行应用', (tester) async {
        await openAt(tester, const Size(360, 800), count: count);
        final titleBefore = tester.getTopLeft(title);
        final position = tester.state<ScrollableState>(list).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        await pageThrough(tester, LogicalKeyboardKey.pageUp, 3);
        expect(tester.getTopLeft(title), titleBefore, reason: '测的不是钉住的排法');
      });

      testWidgets('700×360 矮屏（顶部那一块已滚走）：PageDown、PageUp 不跳过整行应用', (tester) async {
        await openAt(tester, const Size(700, 360), count: count);
        tester.state<ScrollableState>(list).position.jumpTo(400);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text('分应用代理', skipOffstage: false)).bottom,
          lessThanOrEqualTo(0),
          reason: '测的不是矮屏的排法',
        );
        await pageThrough(tester, LogicalKeyboardKey.pageDown, 3);
        await pageThrough(tester, LogicalKeyboardKey.pageUp, 3);
      });

      testWidgets('焦点在搜索框里按 PageDown / PageUp：不抛异常，输入的字和列表位置不变', (tester) async {
        await openAt(tester, const Size(360, 800), count: count);
        await tester.tap(search);
        await tester.enterText(search, '应用');
        await tester.pumpAndSettle();
        final before = pixels(tester);
        for (final key in [LogicalKeyboardKey.pageDown, LogicalKeyboardKey.pageUp, LogicalKeyboardKey.pageDown]) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.focusNode.hasFocus, isTrue);
        expect(editable.controller.text, '应用');
        expect(pixels(tester), before, reason: '焦点在搜索框里时翻页键滚动了列表');
      });

      testWidgets('Ctrl+↓ 按行滚动：仍是一次 50', (tester) async {
        await openAt(tester, const Size(360, 800), count: count);
        await focusApp(tester, fullyShown(tester).first);
        expect(pixels(tester), 0);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(pixels(tester), 50, reason: '按行滚动的距离变了');
      });

      testWidgets('搜不到应用时，焦点在方式三格上按 PageDown / PageUp：不抛异常', (tester) async {
        await openAt(tester, const Size(360, 800), count: count);
        await tester.enterText(search, 'zzz');
        await tester.pumpAndSettle();
        expect(find.text('没有找到应用'), findsOneWidget);
        final mode = find.descendant(of: find.byKey(const ValueKey('split-mode')), matching: find.text('黑名单'));
        final node = Focus.of(tester.element(mode));
        node.requestFocus();
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, node);
        for (final key in [LogicalKeyboardKey.pageDown, LogicalKeyboardKey.pageUp]) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(pixels(tester), 0);
      });
    });

    group('读屏和键盘', () {
      // 这一项在读屏里算不算看得见：不在语义树里，或在树里但标成隐藏，都算看不见
      bool shownToReader(WidgetTester tester, Pattern label) {
        final nodes = find.semantics.byLabel(label).evaluate().toList();
        return nodes.any((n) => !n.getSemanticsData().flagsCollection.isHidden);
      }

      // 读屏里这一项在滚动的内容里：往上有一层带滚动动作的节点，中间没有被移出滚动的内容
      bool inScrollingContent(SemanticsNode node) {
        for (SemanticsNode? n = node.parent; n != null; n = n.parent) {
          if (n.tags?.contains(RenderViewport.excludeFromScrolling) ?? false) return false;
          final data = n.getSemanticsData();
          if (data.hasAction(SemanticsAction.scrollUp) || data.hasAction(SemanticsAction.scrollDown)) return true;
        }
        return false;
      }

      // 滚出屏幕的部分也要找到（默认的查找跳过画不到的那一段）
      final titleAnywhere = find.text('分应用代理', skipOffstage: false);
      final selectAll = find.text('全选', skipOffstage: false);

      testWidgets('700×360 顶部那一块滚出去以后：返回键仍在读屏滚动的内容里，showOnScreen 能把它滚回来', (tester) async {
        final handle = tester.ensureSemantics();
        await openAt(tester, const Size(700, 360));
        tester.state<ScrollableState>(list).position.jumpTo(200);
        await tester.pumpAndSettle();
        expect(tester.getRect(titleAnywhere).bottom, lessThanOrEqualTo(0), reason: '标题应该已经滚出去');

        final back = find.semantics.byLabel('返回');
        expect(inScrollingContent(back.evaluate().single), isTrue, reason: '返回键被移出了滚动的内容，读屏滚不回来');
        tester.semantics.showOnScreen(back);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(titleAnywhere).dy, greaterThanOrEqualTo(0), reason: '读屏够不到滚出去的返回键');
        expect(title.hitTestable(), findsOneWidget);
        handle.dispose();
      });

      testWidgets('700×360 顶部那一块滚出去以后：读屏移到方式三格，showOnScreen 能滚回来', (tester) async {
        final handle = tester.ensureSemantics();
        await openAt(tester, const Size(700, 360));
        tester.state<ScrollableState>(list).position.jumpTo(200);
        await tester.pumpAndSettle();
        final mode = find.descendant(
          of: find.byKey(const ValueKey('split-mode'), skipOffstage: false),
          matching: find.text('黑名单', skipOffstage: false),
        );
        expect(tester.getRect(mode).bottom, lessThanOrEqualTo(0), reason: '方式三格应该已经滚出去');

        tester.semantics.showOnScreen(find.semantics.byLabel(RegExp('黑名单')));
        await tester.pumpAndSettle();
        expect(tester.getRect(mode).top, greaterThanOrEqualTo(0), reason: '方式三格没滚回来');
        expect(mode.hitTestable(), findsOneWidget);
        handle.dispose();
      });

      testWidgets('700×360 顶部那一块刚好滚出去、搜索框有焦点：Shift+Tab 回到「全选」时把它滚出来', (tester) async {
        await openAt(tester, const Size(700, 360));
        await tester.tap(search);
        await tester.pumpAndSettle();
        // 滚到顶部那一块刚好整个移出去：搜索框贴着上沿，下面的应用都没有被它盖住
        final head = pixels(tester) + tester.getRect(search).top;
        tester.state<ScrollableState>(list).position.jumpTo(head);
        await tester.pumpAndSettle();
        expect(tester.getRect(search).top, 0);
        expect(tester.getRect(selectAll).bottom, lessThanOrEqualTo(0), reason: '全选应该已经滚出去');

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(
          find.descendant(of: find.byElementPredicate((e) => e == focused, skipOffstage: false), matching: selectAll),
          findsOneWidget,
          reason: 'Shift+Tab 没有回到全选',
        );
        final rect = tester.getRect(selectAll);
        expect(rect.top, greaterThanOrEqualTo(0), reason: '键盘焦点到了全选，但它还在屏幕外');
        expect(rect.bottom, lessThanOrEqualTo(tester.getRect(search).top), reason: '全选被钉住的搜索框盖住');
      });

      testWidgets('390×844 竖屏：滚到顶部那一块下面、被它盖住的应用，读屏里不算看得见', (tester) async {
        final handle = tester.ensureSemantics();
        await openAt(tester, const Size(390, 844));
        expect(shownToReader(tester, RegExp('应用00')), isTrue);
        // 滚 100：第一项整行移到顶部那一块底下
        tester.state<ScrollableState>(list).position.jumpTo(100);
        await tester.pumpAndSettle();
        expect(find.text('应用00').hitTestable(), findsNothing, reason: '第一项应该被盖住');
        expect(shownToReader(tester, RegExp('应用00')), isFalse, reason: '被盖住的应用在读屏里仍算看得见');
        // 下面露出来的应用照常读得到
        expect(shownToReader(tester, RegExp('应用05')), isTrue);
        handle.dispose();
      });

      // 读屏报的「共几项」：滚动节点的列表项个数只算列出的应用，顶部那一块和搜索框不算
      testWidgets('390×844 竖屏：读屏里列表的项数是列出的应用个数，搜索后跟着变，搜不到时不报个数', (tester) async {
        final handle = tester.ensureSemantics();
        await openAt(tester, const Size(390, 844));
        // 带滚动位置的那个节点（列表分成钉住与滚动两部分时，它是滚动语义节点下面的一层）
        int? count() {
          SemanticsNode? scrolling(SemanticsNode node) {
            if (node.getSemanticsData().scrollExtentMax != null) return node;
            SemanticsNode? found;
            node.visitChildren((child) {
              found = scrolling(child);
              return found == null;
            });
            return found;
          }

          final outer = tester.getSemantics(find.descendant(
            of: list,
            matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ScrollSemantics'),
          ));
          return scrolling(outer)!.getSemanticsData().scrollChildCount;
        }
        expect(count(), 20, reason: '列出 20 个应用时读屏拿到的项数不对');

        // 「应用1」搜到应用10～应用19
        await tester.enterText(search, '应用1');
        await tester.pumpAndSettle();
        expect(count(), 10, reason: '搜索过滤以后项数没有跟着变');

        await tester.enterText(search, 'zzz');
        await tester.pumpAndSettle();
        expect(find.text('应用00'), findsNothing);
        expect(count(), isNull, reason: '搜不到应用时不该报项数');
        handle.dispose();
      });
    });
  });

  testWidgets('桌面平台宽屏：仍是原来的桌面实现', (tester) async {
    await openWide(tester, TargetPlatform.windows);
    expect(find.byType(SplitTunnelingPageDesktop), findsOneWidget);
    expect(find.byType(SplitTunnelingPageMobile), findsNothing);
  });
}

/// 小字放大一倍、大字放大得少，和 Android 14 起的非线性字号同一个走向。
class _NonLinearScaler extends TextScaler {
  const _NonLinearScaler();

  @override
  double scale(double fontSize) => fontSize <= 20 ? fontSize * 2 : 40 + (fontSize - 20) * 0.55;

  @override
  double get textScaleFactor => 2;

  @override
  bool operator ==(Object other) => other is _NonLinearScaler;

  @override
  int get hashCode => (_NonLinearScaler).hashCode;
}

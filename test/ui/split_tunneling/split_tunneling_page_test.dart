import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/desktop/split_tunneling_page_desktop.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/mobile/split_tunneling_page_mobile.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/split_tunneling_page.dart';
import 'package:flutter/foundation.dart';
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
      final app = find.text(name);
      expect(app.hitTestable(), findsOneWidget, reason: '$name 点不到（被盖住或在屏幕外）');
      final rect = tester.getRect(app);
      expect(rect.top, greaterThanOrEqualTo(tester.getRect(search).bottom), reason: '$name 被搜索框盖住');
      expect(rect.bottom, lessThanOrEqualTo(tester.getTopLeft(save).dy), reason: '$name 被保存按钮挡住');
    }

    Future<void> openAt(WidgetTester tester, Size size) async {
      apps = [
        for (var i = 0; i < 20; i++)
          {'appName': '应用${i.toString().padLeft(2, '0')}', 'packageName': 'com.example.app$i', 'firstInstallTime': i, 'isSystemApp': false},
      ];
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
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
  });

  testWidgets('桌面平台宽屏：仍是原来的桌面实现', (tester) async {
    await openWide(tester, TargetPlatform.windows);
    expect(find.byType(SplitTunnelingPageDesktop), findsOneWidget);
    expect(find.byType(SplitTunnelingPageMobile), findsNothing);
  });
}

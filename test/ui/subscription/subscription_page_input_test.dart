import 'package:flutter/rendering.dart';
import 'dart:async';

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 添加订阅页的输入与主操作测试：
/// 1. 订阅链接输入框用 URL 键盘并关闭自动更正（中文输入法下不出全角标点）；
/// 2. 「粘贴」把剪贴板内容填进链接框；
/// 3. 链接为空时保存：写明「请输入订阅链接」，不提交。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
  });

  /// 模拟系统剪贴板里的文本（null = 剪贴板为空）
  void mockClipboard(WidgetTester tester, String? text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return text == null ? null : <String, dynamic>{'text': text};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  Future<void> pumpAddPage(WidgetTester tester, {ThemeData? theme}) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const SubscriptionPage(profileId: null),
        locale: const Locale('zh'),
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 订阅链接输入框（按标签文字定位，不依赖控件顺序）
  Finder linkField() => find.ancestor(
    of: find.text('订阅链接'),
    matching: find.byType(TextField),
  );

  testWidgets('平板（触控、宽 720 以上）：「保存」紧跟着表单，不钉在屏幕最底', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1232);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    final save = find.byKey(const ValueKey('save-subscription'));
    final name = tester.getRect(find.byKey(const ValueKey('subscription-name')));
    expect(save, findsOneWidget);
    expect(tester.getRect(save).top - name.bottom, inInclusiveRange(8, 32));
    expect(tester.getRect(save).width, greaterThan(500));
  });

  testWidgets('平板：表单比屏幕长时「保存」停在屏幕底部，不用滚到头才看得见', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 240);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
    final form = tester.state<ScrollableState>(
      find.ancestor(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(Scrollable)).last,
    );
    expect(form.position.maxScrollExtent, greaterThan(0));
    expect(save.bottom, lessThanOrEqualTo(240));
    expect(save.height, greaterThanOrEqualTo(48));
  });

  testWidgets('平板：表单比屏幕长时出提示：提示在「保存」上面，不盖住它', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 300);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester, theme: lightTheme);
    SnackBarUtil.show('提示');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
    expect(tester.getRect(find.text('提示')).bottom, lessThanOrEqualTo(save.top));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('平板：不管窗口多高，一行、两行的提示都不盖住「保存」；窗口变高变低时不来回换', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(960, 300);
    await pumpAddPage(tester, theme: lightTheme);
    final save = find.byKey(const ValueKey('save-subscription'));
    for (var height = 300.0; height <= 760; height += 6) {
      tester.view.physicalSize = Size(960, height);
      await tester.pumpAndSettle();
      for (final text in ['提示', '第一行\n第二行']) {
        SnackBarUtil.show(text);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        // 提示条的底比文字每边宽出 11 以上
        final toast = tester.getRect(find.text(text)).inflate(11);
        expect(toast.overlaps(tester.getRect(save)), isFalse, reason: '高 $height：$text');
        SnackBarUtil.hideCurrent();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('平板：窗口由矮变高再变矮，「保存」在底栏和表单后面之间换，填的内容还在', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 300);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    await tester.enterText(linkField(), 'https://example.com/sub');
    final save = find.byKey(const ValueKey('save-subscription'));
    for (final (height, pinned) in [(1232.0, false), (300.0, true), (1232.0, false)]) {
      tester.view.physicalSize = Size(960, height);
      await tester.pumpAndSettle();
      expect(save, findsOneWidget);
      expect(tester.getRect(save).bottom, pinned ? greaterThan(height - 40) : lessThan(height - 200));
      expect(tester.widget<TextField>(linkField()).controller!.text, 'https://example.com/sub');
    }
  });

  /// 「保存」紧跟表单、下面只留它自己的边距时，窗口要多高（[bottom] 是键盘和系统栏占的高度）。
  Future<double> heightThatJustFits(WidgetTester tester, double bottom) async {
    tester.view.physicalSize = const Size(960, 1232);
    await tester.pumpAndSettle();
    return tester.getRect(find.byKey(const ValueKey('save-subscription'))).bottom + 16 + bottom;
  }

  for (final (label, keyboard, systemBar, scale) in [
    ('没有键盘', 0.0, 0.0, 1.0),
    ('弹出键盘', 300.0, 0.0, 1.0),
    ('底部有系统栏', 0.0, 24.0, 1.0),
    ('字号 1.5 倍', 0.0, 0.0, 1.5),
  ]) {
    testWidgets('平板、表单刚好放得下时出提示（$label）：提示不盖住「保存」', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 1232);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      tester.view.padding = FakeViewPadding(bottom: systemBar);
      tester.view.viewPadding = FakeViewPadding(bottom: systemBar);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpAddPage(tester, theme: lightTheme);
      final fits = (await heightThatJustFits(tester, keyboard + systemBar)).ceilToDouble();
      for (var height = fits; height <= fits + 100; height++) {
        tester.view.physicalSize = Size(960, height);
        await tester.pumpAndSettle();
        SnackBarUtil.show('剪贴板里没有内容');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final toast = tester.getRect(find.byKey(const ValueKey('toast')));
        final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
        expect(toast.overlaps(save), isFalse, reason: '窗口高 $height：提示 $toast 盖住了「保存」 $save');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('平板：窗口高度一点一点变：「保存」的排法不来回跳，同一个高度从哪边到达都一样', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAddPage(tester, theme: lightTheme);
    // 紧跟表单和钉在底栏时「保存」的位置不同，比位置就知道是哪一种排法
    double saveTop() => tester.getRect(find.byKey(const ValueKey('save-subscription'))).top;
    for (final (ratio, scale) in [(1.0, 1.0), (2.625, 1.0), (1.0, 1.5)]) {
      tester.view.devicePixelRatio = ratio;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      tester.view.physicalSize = Size(960 * ratio, 1232 * ratio);
      await tester.pumpAndSettle();
      final natural = saveTop();
      final fits = tester.getRect(find.byKey(const ValueKey('save-subscription'))).bottom + 16;
      final from = ((fits - 20) * ratio).floor(), to = ((fits + 100) * ratio).ceil();
      Future<double> at(int height) async {
        tester.view.physicalSize = Size(960 * ratio, height.toDouble());
        await tester.pumpAndSettle();
        return saveTop();
      }

      final shrinking = <int, double>{for (var h = to; h >= from; h--) h: await at(h)};
      final growing = <int, double>{for (var h = from; h <= to; h++) h: await at(h)};
      expect(growing, shrinking, reason: '像素比 $ratio、字号 $scale');
      expect(shrinking[to], natural, reason: '空白够多时「保存」紧跟表单');
    }
  });

  testWidgets('平板：焦点在「保存」上时窗口变矮再变高：「保存」换了地方，焦点还在', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 1232);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    final save = find.byKey(const ValueKey('save-subscription'));
    bool focused() => Focus.of(tester.element(find.descendant(of: save, matching: find.text('保存')))).hasPrimaryFocus;
    Focus.of(tester.element(find.descendant(of: save, matching: find.text('保存')))).requestFocus();
    await tester.pumpAndSettle();
    expect(focused(), isTrue);

    tester.view.physicalSize = const Size(960, 300);
    await tester.pumpAndSettle();
    expect(tester.getRect(save).bottom, 300 - 16);
    expect(focused(), isTrue, reason: '「保存」换到底栏以后焦点丢了');
    // 按回车有反应：没填链接，写出来
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('请输入订阅链接'), findsOneWidget);

    tester.view.physicalSize = const Size(960, 1232);
    await tester.pumpAndSettle();
    expect(tester.getRect(save).bottom, lessThan(1232 - 200));
    expect(focused(), isTrue, reason: '「保存」换回表单后面以后焦点丢了');
  });

  testWidgets('手机：「保存」仍在屏幕最底', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    expect(tester.getRect(find.byKey(const ValueKey('save-subscription'))).bottom, greaterThan(860 - 30));
  });

  testWidgets('鼠标操作的平台：标签在输入框上面，输入框不高；保存是右下角一颗正常大小的按钮，旁边有取消；没有返回箭头', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(520, 440);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpAddPage(tester);
      final field = tester.getRect(find.byKey(const ValueKey('subscription-link')));
      final label = tester.getRect(find.text('订阅链接'));
      expect(label.bottom, lessThanOrEqualTo(field.top));
      expect(field.height, lessThanOrEqualTo(44));
      final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
      expect(save.width, lessThan(200));
      expect(save.height, lessThanOrEqualTo(40));
      // Windows 的习惯：主动作在前，取消在最右
      final cancel = tester.getRect(find.byKey(const ValueKey('cancel-subscription')));
      expect(cancel.right, greaterThan(520 - 40));
      expect(save.right, lessThanOrEqualTo(cancel.left));
      expect((cancel.center.dy - save.center.dy).abs(), lessThan(2));
      // 两颗键看得见的底一样大
      Size body(String key) => tester.getSize(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Material && w.shape is StadiumBorder) ||
                (w is Container && w.decoration is ShapeDecoration && (w.decoration! as ShapeDecoration).shape is StadiumBorder),
          ),
        ),
      );
      expect(body('save-subscription'), body('cancel-subscription'));
      expect(find.byIcon(CsIcons.arrowBack), findsNothing);
      // 读屏：输入框的名称里有它的标签（标签在框的外面，也要读得到），填了字以后也在
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), 'https://example.com/sub');
      await tester.pump();
      expect(tester.getSemantics(find.byKey(const ValueKey('subscription-link'))).label, contains('订阅链接'));
      await tester.enterText(find.byKey(const ValueKey('subscription-link')), '');
      await tester.pump();
      // 「选择文件」「粘贴」是两颗小按钮，不是各占半行的大块
      final paste = tester.getRect(find.byKey(const ValueKey('paste-link')));
      expect(paste.width, lessThan(140));
      expect(paste.height, lessThanOrEqualTo(40));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台、字号 1、1.3、2 倍：给提示条在底下空出的那一截和按钮栏一样高', (tester) async {
    tester.view.devicePixelRatio = 1;
    // 窗口矮，表单要滚：按钮栏贴着页面底边
    tester.view.physicalSize = const Size(800, 240);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpAddPage(tester);
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        final page = tester.getRect(find.byType(SubscriptionPage));
        final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
        expect(save.bottom, moreOrLessEquals(page.bottom - 24, epsilon: 0.01), reason: '$scale 倍：按钮栏离页面底边不是 24');
        // 提示条出现在透明的那一层 Scaffold 里，落在它底下空出的那一截上面
        final layer = tester.widget<Scaffold>(
          find.byWidgetPredicate((w) => w is Scaffold && w.backgroundColor == Colors.transparent),
        );
        final reserved = tester.getSize(find.byWidget(layer.bottomNavigationBar!)).height;
        // 按钮栏：那一排键的上面还有 6
        expect(reserved, moreOrLessEquals(page.bottom - save.top + 6, epsilon: 0.01), reason: '$scale 倍：空出的高度和按钮栏不一样');
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  /// 输入框里那一段字的字重。
  FontWeight? fieldWeight(WidgetTester tester, Finder field) =>
      tester.widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText))).style.fontWeight;

  /// 一段文字实际画出来的字重。
  FontWeight? textWeight(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText), matchRoot: true)).text.style?.fontWeight;

  testWidgets('鼠标操作的平台：输入框里的字和框上面的标签用常规字重（和规则页、设置页的输入框一样）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpAddPage(tester);
      final link = find.byKey(const ValueKey('subscription-link'));
      await tester.enterText(link, 'https://example.com/sub');
      await tester.pump();
      expect(fieldWeight(tester, link), FontWeight.w400);
      expect(fieldWeight(tester, find.byKey(const ValueKey('subscription-name'))), FontWeight.w400);
      expect(textWeight(tester, find.text('订阅链接')), FontWeight.w400);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：输入框里的字仍是手机界面的半粗', (tester) async {
    await pumpAddPage(tester);
    expect(fieldWeight(tester, find.byKey(const ValueKey('subscription-link'))), FontWeight.w600);
  });

  bool linkFocused(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(EditableText)),
      )
      .focusNode
      .hasPrimaryFocus;

  testWidgets('保存键的字体和别处一样：用主题的字体和回退表', (tester) async {
    await pumpAddPage(tester, theme: lightTheme);
    final label = find.descendant(of: find.byKey(const ValueKey('save-subscription')), matching: find.byType(RichText));
    final style = tester.renderObject<RenderParagraph>(label).text.style!;
    expect(style.fontFamily, lightTheme.textTheme.labelLarge!.fontFamily);
    expect(style.fontFamilyFallback, lightTheme.textTheme.labelLarge!.fontFamilyFallback);
  });

  testWidgets('鼠标操作的平台：添加订阅打开时光标已经在链接框里，可以直接输入', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpAddPage(tester);
      expect(linkFocused(tester), isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：添加订阅打开时不抢焦点（不然一进来就弹出键盘）', (tester) async {
    await pumpAddPage(tester);
    expect(linkFocused(tester), isFalse);
  });

  testWidgets('触控的平台：保存仍是贴底的整行按钮，有返回箭头', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await pumpAddPage(tester);
    final save = tester.getRect(find.byKey(const ValueKey('save-subscription')));
    expect(save.width, greaterThan(300));
    expect(save.height, greaterThanOrEqualTo(48));
    expect(find.byKey(const ValueKey('cancel-subscription')), findsNothing);
    expect(find.byIcon(CsIcons.arrowBack), findsOneWidget);
  });

  testWidgets('订阅链接输入框用 URL 键盘，关闭自动更正与联想', (tester) async {
    await pumpAddPage(tester);

    final field = tester.widget<TextField>(linkField());
    expect(field.keyboardType, TextInputType.url);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
  });

  testWidgets('点「粘贴」把剪贴板内容填进链接框，去掉首尾空白', (tester) async {
    mockClipboard(tester, '  https://example.com/sub?token=abc\n');
    await pumpAddPage(tester);

    await tester.tap(find.text('粘贴'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(linkField()).controller!.text,
      'https://example.com/sub?token=abc',
    );
  });

  testWidgets('剪贴板为空时点「粘贴」不改动已输入的内容', (tester) async {
    mockClipboard(tester, null);
    await pumpAddPage(tester);
    await tester.enterText(linkField(), 'https://typed.example/sub');

    await tester.tap(find.text('粘贴'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(linkField()).controller!.text,
      'https://typed.example/sub',
    );
  });

  testWidgets('点「粘贴」后在剪贴板返回前离开页面：不再写已销毁的输入框', (tester) async {
    // 剪贴板的回应由测试控制：先挂起，页面销毁后再返回
    final pending = Completer<Map<String, dynamic>?>();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' ? await pending.future : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpAddPage(tester);

    await tester.tap(find.text('粘贴'));
    await tester.pump();
    // 离开页面：整棵树换掉，页面 State 被 dispose
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(<String, dynamic>{'text': 'https://example.com/sub'});
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('链接框里是解析不了的文本时页面照常显示，不在构建时抛异常', (tester) async {
    await pumpAddPage(tester);

    // scheme 里带空格：Uri.parse 会抛 FormatException（粘贴一段带说明文字的链接就是这种）
    await tester.enterText(linkField(), 'my sub: http://example.com/sub');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('订阅链接'), findsOneWidget);
  });

  group('失败的说明下面有「查看解决办法」', () {
    final help = find.byKey(const ValueKey('link-note-help'));
    final launched = <String>[];

    setUp(() {
      launched.clear();
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(launcher, (call) async {
        final args = call.arguments;
        if (call.method == 'launch') launched.add((args as Map)['url'].toString());
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    });

    testWidgets('写着「这不像订阅链接」时点它：打开对应的帮助页，填的内容还在', (tester) async {
      await pumpAddPage(tester);
      expect(help, findsNothing);
      await tester.enterText(linkField(), 'example.com/sub');
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接'), findsOneWidget);
      expect(tester.getSize(help).height, greaterThanOrEqualTo(48));
      // 读屏：说明出现时播报；入口是单独的按钮
      expect(tester.getSemantics(find.text('这不像订阅链接')), isSemantics(label: '这不像订阅链接', isLiveRegion: true));
      expect(tester.getSemantics(help), isSemantics(label: '查看解决办法', isButton: true));
      // 和上面输入框里的字左边对齐
      final typed = find.descendant(of: linkField(), matching: find.byType(EditableText));
      expect(tester.getRect(find.text('这不像订阅链接')).left, closeTo(tester.getRect(typed).left, 0.5));
      await tester.tap(help);
      await tester.pumpAndSettle();
      expect(launched, ['https://clashsing.com/docs/help/not-a-subscription-link/']);
      expect(find.text('example.com/sub'), findsOneWidget);
    });

    testWidgets('写着「这不像订阅链接」时点「复制问题」：复制的文字里没有填的内容', (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpAddPage(tester);
      await tester.enterText(linkField(), 'ss://example-node');
      await tester.pumpAndSettle();
      final copy = find.byKey(const ValueKey('link-note-copy'));
      expect(tester.getSize(copy).height, greaterThanOrEqualTo(48));
      await tester.tap(copy);
      await tester.pump();
      expect(copied.single, allOf(contains('写着「这不像订阅链接」'), contains('/docs/help/not-a-subscription-link/')));
      expect(copied.single, isNot(contains('example-node')));
      expect(find.text('ss://example-node'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('点了「复制问题」再点「粘贴」：不把那段话填进链接，原来填的还在', (tester) async {
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
        if (call.method == 'Clipboard.getData') return <String, dynamic>{'text': clipboard};
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpAddPage(tester);
      await tester.enterText(linkField(), 'example.com/sub');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('link-note-copy')));
      await tester.pump();
      expect(clipboard, isNotNull);
      await tester.tap(find.byKey(const ValueKey('paste-link')));
      await tester.pump();
      expect(find.text('example.com/sub'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    // 剪贴板里的文字不是从页面现在写的那句说明复制的：从订阅条目复制的，或者复制以后说明没了、换了一句
    for (final (label, locale, typed, message) in [
      ('页面没有说明，中文', const Locale('zh'), 'https://example.com/sub', '更新失败：超时'),
      ('页面没有说明，英文', const Locale('en'), 'https://example.com/sub', 'Update failed: timed out'),
      ('页面写着另一句说明', const Locale('zh'), 'example.com/sub', '更新失败：超时'),
    ]) {
      testWidgets('剪贴板里是别处复制的问题文字时点「粘贴」：已填的链接不变（$label）', (tester) async {
        mockClipboard(
          tester,
          subscriptionProblemText(locale, SyncFailure.timeout, message: message, version: '9.8.7', link: 'https://example.com/sub'),
        );
        await pumpAddPage(tester);
        await tester.enterText(linkField(), typed);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('paste-link')));
        await tester.pumpAndSettle(const Duration(seconds: 5));
        expect(tester.widget<TextField>(linkField()).controller!.text, typed);
      });
    }

    testWidgets('粘贴的是问题文字：提示剪贴板里是刚复制的问题，不说「这不像订阅链接」（框里可能正填着对的链接）', (tester) async {
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
        if (call.method == 'Clipboard.getData') return <String, dynamic>{'text': clipboard};
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpAddPage(tester);
      // 链接框下面也会写「这不像订阅链接」，只看提示条里的
      Finder toast(String text) => find.descendant(of: find.byKey(const ValueKey('toast')), matching: find.text(text));
      Future<void> paste() async {
        await tester.tap(find.byKey(const ValueKey('paste-link')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tester.enterText(linkField(), 'example.com/sub');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('link-note-copy')));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await paste();
      expect(find.text('剪贴板里没有内容'), findsNothing, reason: '剪贴板里有问题文字，却提示没有内容');
      expect(toast('剪贴板里是刚复制的问题，请先复制订阅链接'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // 链接改对、页面上的说明收起以后也一样
      await tester.enterText(linkField(), 'https://example.com/sub');
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接'), findsNothing);
      await paste();
      expect(find.text('剪贴板里没有内容'), findsNothing);
      expect(toast('剪贴板里是刚复制的问题，请先复制订阅链接'), findsOneWidget);
      expect(tester.widget<TextField>(linkField()).controller!.text, 'https://example.com/sub');
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('链接改对以后，说明和「查看解决办法」一起收起', (tester) async {
      await pumpAddPage(tester);
      await tester.enterText(linkField(), 'example.com/sub');
      await tester.pumpAndSettle();
      expect(help, findsOneWidget);
      await tester.enterText(linkField(), 'https://example.com/sub');
      await tester.pumpAndSettle();
      expect(help, findsNothing);
    });

    testWidgets('鼠标操作的平台：只有说明，没有「查看解决办法」', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpAddPage(tester);
        await tester.enterText(find.byType(TextField).first, 'example.com/sub');
        await tester.pumpAndSettle();
        expect(find.text('这不像订阅链接'), findsOneWidget);
        expect(help, findsNothing);
        // 说明是红字：框也是红的，不是聚焦的深蓝；改对了框变回深蓝
        FieldFrame frame() =>
            tester.widget(find.ancestor(of: find.byType(TextField).first, matching: find.byType(FieldFrame)));
        expect(frame().error, isTrue);
        await tester.enterText(find.byType(TextField).first, 'https://example.com/sub');
        await tester.pumpAndSettle();
        expect(frame().error, isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  testWidgets('链接为空时点「保存」：输入框下面写「请输入订阅链接」，不提交', (tester) async {
    await pumpAddPage(tester);

    final save = find.text('保存');
    expect(save, findsOneWidget);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('请输入订阅链接'), findsOneWidget);
  });

  // 说明写在框里时，框跟着变高，字贴着下面的红线
  for (final (typed, said) in [('', '请输入订阅链接'), ('http://[', '这不像订阅链接')]) {
    testWidgets('链接「$typed」点「保存」：红框只围着输入框，高度不变；「$said」写在框的下面；一改字就都撤掉', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      await tester.enterText(linkField(), typed);
      await tester.pumpAndSettle();
      final frame = find.ancestor(of: linkField(), matching: find.byType(FieldFrame));
      final before = tester.getSize(frame);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(tester.widget<FieldFrame>(frame).error, isTrue);
      expect(tester.getSize(frame), before);
      expect(find.text(said), findsOneWidget);
      expect(tester.getRect(find.text(said)).top, greaterThanOrEqualTo(tester.getRect(frame).bottom + 6));
      // 和框里的字左边对齐
      expect(tester.getRect(find.text(said)).left, tester.getRect(find.text('订阅链接')).left);

      await tester.enterText(linkField(), 'https://example.com/sub');
      await tester.pumpAndSettle();
      expect(tester.widget<FieldFrame>(frame).error, isFalse);
      expect(find.text(said).hitTestable(), findsNothing);
    });
  }

  testWidgets('没改内容再点一次「保存」：读屏再播报一次原因', (tester) async {
    await pumpAddPage(tester);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    // 第一次由出现的那一句自己播报（liveRegion），不重复
    expect(tester.takeAnnouncements(), isEmpty);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), ['请输入订阅链接']);
  });

  testWidgets('输入时就写着「这不像订阅链接」：第一次点「保存」换上的那一句自己播报，再点一次才替它说', (tester) async {
    await pumpAddPage(tester);
    await tester.enterText(linkField(), '1.2.3.4:8080/sub');
    await tester.pumpAndSettle();
    expect(find.text('这不像订阅链接'), findsOneWidget);
    expect(tester.takeAnnouncements(), isEmpty);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      isEmpty,
      reason: '换上的那一句自己播报（liveRegion），不重复',
    );
    // 没改内容再点一次：那一句没变，替读屏说一遍
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), ['这不像订阅链接，要以 http:// 或 https:// 开头']);
  });

  testWidgets('点「保存」以后写的还是输入时提醒的那一句：第一次点就替读屏说一遍', (tester) async {
    await pumpAddPage(tester);
    await tester.enterText(linkField(), 'vless://id@2001:db8::1:443');
    await tester.pumpAndSettle();
    expect(find.text('这不像订阅链接'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('这不像订阅链接'), findsOneWidget);
    expect(tester.takeAnnouncements().map((a) => a.message), ['这不像订阅链接']);
  });

  for (final typed in ['example.com/sub', 'https：//example.com/sub']) {
    testWidgets('链接「$typed」点「保存」：不去下载，说清楚要怎么开头；一改对就撤掉', (tester) async {
      await pumpAddPage(tester);
      await tester.enterText(linkField(), typed);
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(find.text('这不像订阅链接，要以 http:// 或 https:// 开头'), findsOneWidget);
      expect(find.byKey(const ValueKey('save-failure')), findsNothing, reason: '没有提交，就没有「保存失败」');
      expect(find.byKey(const ValueKey('link-note-help')), findsOneWidget);

      await tester.enterText(linkField(), 'https://example.com/sub');
      await tester.pumpAndSettle();
      expect(find.textContaining('这不像订阅链接').hitTestable(), findsNothing);
    });
  }

  testWidgets('填的是单个节点、没改内容再点一次「保存」：读屏再播报一次页面上的那一句', (tester) async {
    // 过得了校验的链接，保存时会先看有没有别的订阅
    late final AppDatabase db;
    await tester.runAsync(() async {
      db = AppDatabase(NativeDatabase.memory());
      final profiles = ProfileRepository(db: db);
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
    });
    addTearDown(() => tester.runAsync(db.close));
    await pumpAddPage(tester);
    await tester.enterText(linkField(), 'ss://example-node');
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final note = find.descendant(of: find.byKey(const ValueKey('save-failure')), matching: find.byType(Text));
    final said = tester.widget<Text>(note).data;
    // 第一次由换上的那一句自己播报（liveRegion），不重复
    expect(tester.takeAnnouncements(), isEmpty);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(note).data, said);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      [said],
      reason: '单个节点的链接再次保存失败，页面上的那一句没有变，要替读屏说一遍',
    );
  });

  testWidgets('链接解析不了：点「保存」以后才写「这不像订阅链接」，安卓上带「查看解决办法」', (tester) async {
    await pumpAddPage(tester);
    await tester.enterText(linkField(), 'https://user:pass');
    await tester.pumpAndSettle();
    expect(find.text('这不像订阅链接'), findsNothing);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('这不像订阅链接'), findsOneWidget);
    expect(find.byKey(const ValueKey('link-note-help')), findsOneWidget);
    // 这一句点了「保存」才出现，由它自己播报（liveRegion），不重复
    expect(tester.takeAnnouncements(), isEmpty);
  });

  group('链接下面那一句出现、换一句、撤掉时，下面的几块', () {
    Finder paste() => find.byKey(const ValueKey('paste-link'));

    /// 一帧一帧走到停下，记下「粘贴」那一块每一帧的上沿（第一个数是动之前的）。
    Future<List<double>> track(WidgetTester tester, double from) async {
      final tops = [from];
      for (var i = 0; i < 40; i++) {
        await tester.pump(i == 0 ? Duration.zero : const Duration(milliseconds: 16));
        tops.add(tester.getTopLeft(paste()).dy);
      }
      return tops;
    }

    /// 朝一个方向走完全程，中间没有一帧跳过一大截（全程的三成以上）。
    void expectSmooth(List<double> tops, {required bool down}) {
      final total = (tops.last - tops.first).abs();
      expect(down ? tops.last - tops.first : tops.first - tops.last, greaterThan(15));
      for (var i = 1; i < tops.length; i++) {
        final step = down ? tops[i] - tops[i - 1] : tops[i - 1] - tops[i];
        expect(step, greaterThanOrEqualTo(-0.01), reason: '第 $i 帧往回走：$tops');
        expect(step, lessThan(total * 0.3), reason: '第 $i 帧跳了一截：$tops');
      }
    }

    testWidgets('平滑地让开、平滑地收回，没有一帧跳过去', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      var top = tester.getTopLeft(paste()).dy;
      // 出现
      await tester.tap(find.text('保存'));
      expectSmooth(await track(tester, top), down: true);

      // 一句换成另一句，多出「查看解决办法」那一行
      top = tester.getTopLeft(paste()).dy;
      await tester.enterText(linkField(), 'abc');
      final swapped = await track(tester, top);
      expect(find.text('这不像订阅链接'), findsOneWidget);
      expectSmooth(swapped, down: true);

      // 撤掉
      top = tester.getTopLeft(paste()).dy;
      await tester.enterText(linkField(), 'https://example.com/sub');
      expectSmooth(await track(tester, top), down: false);
    });

    testWidgets('在输入框里点过、光标下面有手柄时点「保存」：手柄收起，不盖住下面那一句；焦点还在，再点输入框手柄又出来', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      final handle = find.byWidgetPredicate(
        (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_TextSelectionHandlePainter',
      );
      final editable = find.descendant(of: linkField(), matching: find.byType(EditableText));
      await tester.enterText(linkField(), 'https://example.com:port/sub');
      await tester.tapAt(tester.getTopLeft(editable) + const Offset(2, 8));
      await tester.pumpAndSettle();
      expect(handle, findsOneWidget);

      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('这不像订阅链接'), findsOneWidget);
      expect(handle, findsNothing);
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);

      await tester.tapAt(tester.getTopRight(editable) + const Offset(-4, 8));
      await tester.pumpAndSettle();
      expect(handle, findsOneWidget);
    });

    testWidgets('那一句跟着高度淡入', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      await tester.tap(find.text('保存'));
      await tester.pump();
      double opacity() => tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('请输入订阅链接'),
              matching: find.descendant(of: find.byType(Unfold), matching: find.byType(FadeTransition)),
            ),
          )
          .fold(1, (all, f) => all * f.opacity.value);
      final seen = <double>[];
      for (var t = 0; t < Motion.open.inMilliseconds; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        seen.add(opacity());
      }
      expect(seen.first, 0);
      expect(seen.where((o) => o > 0 && o < 1).length, greaterThan(2));
      expect(seen, orderedEquals([...seen]..sort()));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
    });

    testWidgets('粘贴了对的链接：红框淡出的途中一直是红的，不先变成深蓝', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      Finder ring(String key) => find.descendant(
        of: find.ancestor(of: linkField(), matching: find.byType(FieldFrame)),
        matching: find.byKey(ValueKey(key)),
      );
      final red = ring('field-frame-error');
      final blue = ring('field-frame');
      Color color() => ((tester.widget<DecoratedBox>(red).decoration as BoxDecoration).border! as Border).top.color;
      // 框透明以后仍在树上、颜色不变，所以另看它实际的透明度（离框最近的那一层）
      double opacity(Finder ring) => tester
          .widget<FadeTransition>(find.ancestor(of: ring, matching: find.byType(FadeTransition)).first)
          .opacity
          .value;
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      final errorColor = color();
      mockClipboard(tester, 'https://example.com/sub');
      await tester.tap(paste());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('https://example.com/sub'), findsOneWidget);
      expect(color(), errorColor);
      expect(opacity(red), inExclusiveRange(0, 1), reason: '红框应当正在淡出');
      await tester.pumpAndSettle();
      expect(opacity(red), 0, reason: '淡出走完，红框应当消失');
      // 之后点进输入框，仍是平时聚焦的深蓝框
      await tester.tap(linkField());
      await tester.pumpAndSettle();
      expect(opacity(red), 0);
      expect(opacity(blue), 1, reason: '聚焦的深蓝框应当出现');
    });

    testWidgets('一句换成另一句：字在同一个高度上换，不上下错开', (tester) async {
      await pumpAddPage(tester, theme: lightTheme);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(find.text('请输入订阅链接')).dy;
      await tester.enterText(linkField(), 'abc');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('这不像订阅链接')).dy, top);
    });

    testWidgets('系统关了动画：一步到位', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpAddPage(tester, theme: lightTheme);
      for (final act in [
        () => tester.tap(find.text('保存')),
        () => tester.enterText(linkField(), 'abc'),
        () => tester.enterText(linkField(), 'https://example.com/sub'),
      ]) {
        final top = tester.getTopLeft(paste()).dy;
        await act();
        final tops = await track(tester, top);
        expect(tops.last, isNot(top));
        expect(tops.skip(1).toSet(), hasLength(1), reason: '$tops');
      }
    });
  });

  testWidgets('盘符路径里的非法字符（Uri.file 抛 ArgumentError）也不在构建时崩', (tester) async {
    await pumpAddPage(tester);

    // 以盘符开头会走 Uri.file，路径里的 ? 抛 ArgumentError（不是 FormatException）
    await tester.enterText(linkField(), r'C:\sub?1.json');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('订阅链接'), findsOneWidget);
  });
}

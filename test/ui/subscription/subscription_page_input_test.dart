import 'dart:async';

import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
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

  Future<void> pumpAddPage(WidgetTester tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);

    await tester.pumpWidget(
      MaterialApp(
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

  bool linkFocused(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(of: find.byKey(const ValueKey('subscription-link')), matching: find.byType(EditableText)),
      )
      .focusNode
      .hasPrimaryFocus;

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

  testWidgets('链接为空时点「保存」：输入框下面写「请输入订阅链接」，不提交', (tester) async {
    await pumpAddPage(tester);

    final save = find.text('保存');
    expect(save, findsOneWidget);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('请输入订阅链接'), findsOneWidget);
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

import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 添加订阅页的输入与主操作测试：
/// 1. 订阅链接输入框用 URL 键盘并关闭自动更正（中文输入法下不出全角标点）；
/// 2. 「粘贴」把剪贴板内容填进链接框；
/// 3. 页面里有带文字的「导入」按钮，和右上角图标走同一条提交路径。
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

    await tester.tap(find.byIcon(Icons.content_paste));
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

    await tester.tap(find.byIcon(Icons.content_paste));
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

    await tester.tap(find.byIcon(Icons.content_paste));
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

  testWidgets('页面里有带文字的「导入」按钮，链接为空时点它提示请输入订阅链接', (tester) async {
    await pumpAddPage(tester);

    final importButton = find.widgetWithText(FilledButton, '导入');
    expect(importButton, findsOneWidget);

    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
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

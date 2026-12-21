import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页：没连上、前面有一句「怎么办」时，内核的原文单独一段，
/// 字放大、英文界面下也看得见，能一键复制（那一句可能叫人把原文发给订阅的提供方）。
void main() {
  setUp(SettingsStorage.mockInit);
  tearDown(() => DesktopLog.failureReason.value = null);

  const raw =
      'decode config: outbounds[4].transport: unknown transport type: xhttp; '
      'initialize outbound[5]: bad port range: 443,20000:30000 (server example.com)';
  const reasonKey = ValueKey('home-idle-reason');

  Future<DesktopHomeRig> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(856, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
    DesktopLog.failureReason.value = raw;
    await tester.pump();
    await tester.pumpWidget(rig.page(locale: const Locale('en')));
    await tester.pumpAndSettle();
    return rig;
  }

  RenderParagraph paragraphOf(WidgetTester tester, String text) => tester
      .renderObjectList<RenderParagraph>(find.descendant(of: find.byKey(reasonKey), matching: find.byType(RichText)))
      .singleWhere((p) => p.text.toPlainText() == text);

  testWidgets('英文、1.5 倍字号、856 宽：「怎么办」那一句整句写出，下面的原文单独一段看得见，字更小、颜色更淡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester);
      final en = lookupS(const Locale('en'));
      final hint = paragraphOf(tester, en.connectFailBadConfig);
      expect(hint.didExceedMaxLines, isFalse, reason: '那一句是固定的说明，不截断');
      final line = paragraphOf(tester, raw);
      expect(line.size.height, greaterThan(0));
      // 原文开头那几个字画出来了
      expect(line.getPositionForOffset(Offset(line.size.width, line.size.height - 1)).offset, greaterThan(0));
      expect(
        tester.getTopLeft(find.text(raw)).dy,
        greaterThan(tester.getTopLeft(find.text(en.connectFailBadConfig)).dy),
      );
      // 原文和说明在样子上分得开：小一号、颜色不同
      final hintStyle = tester.widget<Text>(find.text(en.connectFailBadConfig)).style!;
      final rawStyle = tester.widget<Text>(find.text(raw)).style!;
      expect(rawStyle.fontSize, lessThan(hintStyle.fontSize!));
      expect(rawStyle.color, isNot(hintStyle.color));
      // 截断时悬停看得到全文
      expect(
        find.ancestor(of: find.text(raw), matching: find.byWidgetPredicate((w) => w is FullTextTip && w.message == raw)),
        findsOneWidget,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('读屏只读一遍原文：悬停提示（同一段全文）不再单独挂一个提示', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final handle = tester.ensureSemantics();
    try {
      await open(tester);
      expect(find.semantics.byPredicate((n) => n.label.contains(raw)), findsAtLeast(1), reason: '原文本身照旧读得到');
      expect(find.semantics.byPredicate((n) => n.tooltip.contains(raw)), findsNothing);
    } finally {
      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('读屏读「Copy」按钮时说清复制的是什么，不只读「Copy」；看得见的字仍是「Copy」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final handle = tester.ensureSemantics();
    try {
      await open(tester);
      final copy = find.descendant(of: find.byKey(reasonKey), matching: find.widgetWithText(TextButton, 'Copy'));
      expect(copy, findsOneWidget, reason: '看得见的字不变');
      expect(
        tester.getSemantics(copy),
        matchesSemantics(
          label: 'Copy error message',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(find.semantics.byLabel('Copy'), findsNothing, reason: '按钮里的字不再单独读');
    } finally {
      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('「Copy」和旁边的原文用同一种字体（不退回到系统默认字体）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester);
      final copyFont = paragraphOf(tester, 'Copy').text.style?.fontFamily;
      final rawFont = paragraphOf(tester, raw).text.style?.fontFamily;
      expect(rawFont, isNotNull);
      expect(copyFont, rawFont);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('点原文旁边的「Copy」：完整的原文进剪贴板，提示「Copied」', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    try {
      await open(tester);
      final copy = find.descendant(of: find.byKey(reasonKey), matching: find.widgetWithText(TextButton, 'Copy'));
      expect(copy, findsOneWidget);
      await tester.tap(copy);
      await tester.pump();
      expect(copied, raw);
      expect(find.text('Copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、已连接：窗口窄、字多的语言、系统字号调大时，出站模式的三个词
/// 不折成两截（「Glob / al」）。三个词和出口放不进一排时，出口换到下一行。
void main() {
  setUp(SettingsStorage.mockInit);

  const mode = ValueKey('home-mode');
  const strip = ValueKey('home-strip');
  const hint = ValueKey('home-mode-hint');

  Future<void> open(WidgetTester tester, double width, Locale locale, double scale) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState());
    await tester.pump();
    await tester.pumpWidget(rig.page(locale: locale, textScale: scale));
    await tester.pumpAndSettle();
  }

  /// 模式格子里的字：每一个都是一行
  void expectOneLine(WidgetTester tester) {
    final texts = tester.widgetList<Text>(find.descendant(of: find.byKey(mode), matching: find.byType(Text)));
    expect(texts, isNotEmpty);
    for (final t in texts) {
      expect(t.maxLines, 1, reason: '「${t.data}」折成了两行');
    }
  }

  for (final width in [494.0, 560.0, 640.0]) {
    testWidgets('英文、1.5 倍字号、内容宽 $width：三个词都是一行，出口在它们下面', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width, const Locale('en'), 1.5);
        expect(tester.takeException(), isNull);
        expectOneLine(tester);
        final m = tester.getRect(find.byKey(mode));
        final s = tester.getRect(find.byKey(strip));
        expect(s.top, greaterThanOrEqualTo(m.bottom - 0.5));
        expect(s.right, lessThanOrEqualTo(width));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('中文、平常字号、内容宽 494：放得下，出口仍在同一排的右边', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 494, const Locale('zh'), 1);
      expect(tester.takeException(), isNull);
      expectOneLine(tester);
      final m = tester.getRect(find.byKey(mode));
      final s = tester.getRect(find.byKey(strip));
      expect(s.left, greaterThanOrEqualTo(m.right));
      expect((s.center.dy - m.center.dy).abs(), lessThan(2));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final width in [660.0, 700.0]) {
    testWidgets('英文、1.5 倍字号、内容宽 $width：开关和说明同排只分到一半宽度时，说明换到下一行，三个词都是一行', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(tester, width, const Locale('en'), 1.5);
        expect(tester.takeException(), isNull);
        expectOneLine(tester);
        final m = tester.getRect(find.byKey(mode));
        expect(tester.getRect(find.byKey(hint)).top, greaterThanOrEqualTo(m.bottom - 0.5));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('英文、1.5 倍字号、内容宽 760：出口换到下一行后开关那一段够宽，说明仍和开关同排', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 760, const Locale('en'), 1.5);
      expect(tester.takeException(), isNull);
      expectOneLine(tester);
      final m = tester.getRect(find.byKey(mode));
      final h = tester.getRect(find.byKey(hint));
      expect(tester.getRect(find.byKey(strip)).top, greaterThanOrEqualTo(m.bottom - 0.5));
      expect(h.left, greaterThanOrEqualTo(m.right));
      expect((h.center.dy - m.center.dy).abs(), lessThan(2));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('中文、平常字号、内容宽 1000：说明和开关同排，出口在同一排的右边', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, 1000, const Locale('zh'), 1);
      expect(tester.takeException(), isNull);
      expectOneLine(tester);
      final m = tester.getRect(find.byKey(mode));
      final h = tester.getRect(find.byKey(hint));
      final s = tester.getRect(find.byKey(strip));
      expect(h.left, greaterThanOrEqualTo(m.right));
      expect((h.center.dy - m.center.dy).abs(), lessThan(2));
      expect(s.left, greaterThanOrEqualTo(h.right));
      expect((s.center.dy - m.center.dy).abs(), lessThan(2));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

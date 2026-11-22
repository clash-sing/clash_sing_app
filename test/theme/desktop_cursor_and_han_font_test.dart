import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台：设置页这类 ListTile 的行用箭头光标；繁体界面的汉字用繁体的系统字体。
void main() {
  Future<MouseCursor?> tileCursor(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: Scaffold(body: ListTile(title: const Text('row'), onTap: () {})),
      ),
    );
    final ink = tester.widget<InkWell>(find.descendant(of: find.byType(ListTile), matching: find.byType(InkWell)));
    return WidgetStateProperty.resolveAs<MouseCursor?>(ink.mouseCursor, <WidgetState>{});
  }

  testWidgets('鼠标操作的平台：能点的 ListTile 行是箭头光标', (tester) async {
    for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        expect(await tileCursor(tester), SystemMouseCursors.basic, reason: '$platform');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  testWidgets('触控的平台：ListTile 行的光标不变', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      expect(await tileCursor(tester), SystemMouseCursors.click);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('繁体界面：汉字落到繁体的系统字体，emoji 的顺序不变', () {
    expect(DesktopLook.traditionalFontFallback(TargetPlatform.windows).first, 'Microsoft JhengHei UI');
    expect(DesktopLook.traditionalFontFallback(TargetPlatform.macOS).first, 'PingFang TC');
    expect(DesktopLook.traditionalFontFallback(TargetPlatform.linux).first, 'Noto Sans CJK TC');
    for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
      expect(
        DesktopLook.traditionalFontFallback(platform).skip(1),
        DesktopLook.fontFallback(platform).skip(1),
        reason: '$platform',
      );
    }
    // 简体和英文界面不变
    expect(DesktopLook.fontFallback(TargetPlatform.windows).first, 'Microsoft YaHei UI');
  });

  test('哪些界面语言算繁体：zh-Hant，以及没有写字形但地区是台港澳的 zh', () {
    expect(DesktopLook.usesTraditionalHan(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')), isTrue);
    expect(DesktopLook.usesTraditionalHan(const Locale('zh', 'TW')), isTrue);
    expect(DesktopLook.usesTraditionalHan(const Locale('zh', 'HK')), isTrue);
    expect(DesktopLook.usesTraditionalHan(const Locale('zh')), isFalse);
    expect(DesktopLook.usesTraditionalHan(const Locale('zh', 'CN')), isFalse);
    expect(DesktopLook.usesTraditionalHan(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'HK')), isFalse);
    expect(DesktopLook.usesTraditionalHan(const Locale('en')), isFalse);
  });

  test('主题：繁体的那一份文字用繁体的回退表，和简体的那一份不是同一份', () {
    final host = io.Platform.isWindows
        ? TargetPlatform.windows
        : io.Platform.isMacOS
        ? TargetPlatform.macOS
        : TargetPlatform.linux;
    final hant = appTheme(Brightness.light, connected: false, traditional: true);
    final hans = appTheme(Brightness.light, connected: false);
    expect(hant.textTheme.bodyMedium!.fontFamilyFallback, DesktopLook.traditionalFontFallback(host));
    expect(hans.textTheme.bodyMedium!.fontFamilyFallback, DesktopLook.fontFallback(host));
    expect(identical(appTheme(Brightness.light, connected: false, traditional: true), hant), isTrue);
  });

  testWidgets('主题：ListTile 的标题和说明也走同一张回退表，繁体的那一份用繁体的', (tester) async {
    final host = io.Platform.isWindows
        ? TargetPlatform.windows
        : io.Platform.isMacOS
        ? TargetPlatform.macOS
        : TargetPlatform.linux;
    Future<List<String>?> fallbackOf(String text, {required bool traditional}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false, traditional: traditional),
          home: const Scaffold(body: ListTile(title: Text('title'), subtitle: Text('subtitle'))),
        ),
      );
      // 换主题有一段渐变：等它走完再取样式
      await tester.pumpAndSettle();
      final rich = tester.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText)));
      return rich.text.style!.fontFamilyFallback;
    }

    for (final text in ['title', 'subtitle']) {
      expect(
        await fallbackOf(text, traditional: true),
        DesktopLook.traditionalFontFallback(host),
        reason: 'ListTile 的 $text：繁体界面要用繁体的回退表',
      );
      expect(
        await fallbackOf(text, traditional: false),
        DesktopLook.fontFallback(host),
        reason: 'ListTile 的 $text：其余界面要用原来的回退表',
      );
    }
  });
}

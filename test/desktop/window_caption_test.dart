import 'dart:io' show Platform;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

void main() {
  test('不要系统标题栏的平台：Windows 和 macOS；Linux 仍用系统的', () {
    expect(ownsTitleBar(TargetPlatform.windows), isTrue);
    expect(ownsTitleBar(TargetPlatform.macOS), isTrue);
    expect(ownsTitleBar(TargetPlatform.linux), isFalse);
    expect(ownsTitleBar(TargetPlatform.android), isFalse);
  });

  testWidgets('Windows：窗口顶上一条自己画，右边是最小化、最大化、关闭三个按钮，其余能拖动窗口', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))),
      );
      expect(find.byType(WindowCaptionButton), findsNWidgets(3));
      expect(find.byType(DragToMoveArea), findsOneWidget);
      final bar = tester.getRect(find.byKey(const ValueKey('window-caption')));
      expect(bar.top, 0);
      expect(bar.height, WindowCaptionBar.height);
      expect(tester.getRect(find.text('内容')).top, greaterThanOrEqualTo(bar.bottom));
      // 关闭在最右
      expect(tester.getRect(find.byType(WindowCaptionButton).last).right, bar.right);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('macOS：窗口顶上同样留出一条，和 Windows 一样高，给系统的红黄绿三个按钮；自己不画按钮，整条能拖动窗口', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))),
    );
    expect(find.byType(WindowCaptionButton), findsNothing);
    final bar = tester.getRect(find.byKey(const ValueKey('window-caption')));
    expect(bar.top, 0);
    expect(bar.height, WindowCaptionBar.height);
    expect(tester.getRect(find.byType(DragToMoveArea)), bar);
    expect(tester.getRect(find.text('内容')).top, greaterThanOrEqualTo(bar.bottom));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Windows：三个按钮各有读屏名称', (tester) async {
    final handle = tester.ensureSemantics();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: WindowCaptionBar(child: Text('内容'))),
        ),
      );
      for (final name in ['最小化', '最大化', '关闭']) {
        // ignore: deprecated_member_use
        expect(tester.getSemantics(find.bySemanticsLabel(name)), containsSemantics(label: name, isButton: true));
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    }
  });

  testWidgets('Windows：窗口失去焦点时三个按钮变淡，回到前台时恢复（和系统的窗口一样）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))));
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: find.byType(WindowCaptionButton).first, matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      expect(opacity(), 1);
      final listener = tester.state(find.byType(WindowCaptionBar)) as DesktopWindowListener;
      listener.onWindowBlur();
      await tester.pumpAndSettle();
      expect(opacity(), lessThan(1));
      listener.onWindowFocus();
      await tester.pumpAndSettle();
      expect(opacity(), 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('macOS：系统的三个按钮跟着它们身后的顶条变深浅。浅色主题连上后顶条是深蓝，按钮要按深色窗口画', (tester) async {
    const wire = MethodChannel('com.clashsing.desktop');
    final messenger = tester.binding.defaultBinaryMessenger;
    final sent = <Object?>[];
    messenger.setMockMethodCallHandler(wire, (call) async {
      if (call.method == 'setTitleBarDark') sent.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(wire, null));
    Future<void> show(Brightness brightness, {required bool connected}) async {
      final tone = DesktopTone.resolve(brightness, connected: connected);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness, extensions: [tone.frame, tone]),
          themeAnimationDuration: Duration.zero,
          home: const Scaffold(body: WindowCaptionBar(child: Text('内容'))),
        ),
      );
      await tester.pump();
    }

    // 上一次送的是什么由前面的测试决定，先定下来
    await MacDesktopChannel.instance.setTitleBarDark(true);
    sent.clear();
    await show(Brightness.light, connected: false);
    expect(sent, [false]);
    await show(Brightness.light, connected: true);
    expect(sent, [false, true]);
    await show(Brightness.dark, connected: true);
    await show(Brightness.dark, connected: false);
    expect(sent, [false, true], reason: '深浅没变，不重复送');
    await show(Brightness.light, connected: false);
    expect(sent, [false, true, false]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS), skip: !Platform.isMacOS);

  testWidgets('触控的平台（Android）：窗口顶上不画这一条，也没有三个按钮', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))));
    expect(find.text('内容'), findsOneWidget);
    expect(find.byKey(const ValueKey('window-caption')), findsNothing);
    expect(find.byType(WindowCaptionButton), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

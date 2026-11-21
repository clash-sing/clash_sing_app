import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

  testWidgets('macOS 和触控的平台：不画这一条（macOS 的三个按钮是系统画的）', (tester) async {
    for (final p in [TargetPlatform.macOS, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = p;
      try {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))));
        expect(find.byType(WindowCaptionButton), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });
}

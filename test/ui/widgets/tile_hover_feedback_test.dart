import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台：能点的 Tile 鼠标移上去都有反馈——平时没有底色的行换底色，实心的块整块变淡。
void main() {
  const radius = BorderRadius.all(Radius.circular(8));

  Future<void> pump(WidgetTester tester, Tile tile) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(body: Center(child: SizedBox(width: 200, child: tile))),
      ),
    );
  }

  Future<void> hover(WidgetTester tester) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('node-a')));
    await tester.pumpAndSettle();
  }

  double opacity(WidgetTester tester) =>
      tester.widget<Opacity>(find.descendant(of: find.byType(Pressable), matching: find.byType(Opacity)).first).opacity;

  Color? fill(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.ancestor(of: find.text('node-a'), matching: find.byType(DecoratedBox)).first,
    );
    return (box.decoration as BoxDecoration).color;
  }

  testWidgets('实心、能点的 Tile：鼠标移上去整块变淡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, Tile(radius: radius, solid: true, onTap: () {}, child: const Text('node-a')));
      expect(opacity(tester), 1);
      final before = fill(tester);
      await hover(tester);
      expect(fill(tester), before, reason: '实心的块悬停时不换底色');
      expect(opacity(tester), lessThan(1), reason: '实心的块鼠标移上去没有任何反馈');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('指定了别的底色（选中的深蓝）的能点的 Tile：同样变淡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(
        tester,
        Tile(radius: radius, color: const Color(0xFF123456), selected: true, onTap: () {}, child: const Text('node-a')),
      );
      await hover(tester);
      expect(fill(tester), const Color(0xFF123456));
      expect(opacity(tester), lessThan(1), reason: '有自己底色的块鼠标移上去没有任何反馈');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('平时没有底色的行：鼠标移上去换底色，不变淡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, Tile(radius: radius, onTap: () {}, child: const Text('node-a')));
      final before = fill(tester);
      await hover(tester);
      expect(fill(tester), isNot(before));
      expect(opacity(tester), 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('自己画悬停底色的行（不按鼠标的尺寸收的 Tile）：不变淡', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, Tile(radius: radius, adapt: false, onTap: () {}, child: const Text('node-a')));
      await hover(tester);
      expect(opacity(tester), 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

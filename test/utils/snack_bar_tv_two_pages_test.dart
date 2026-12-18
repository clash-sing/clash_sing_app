import 'dart:async';

import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/tv_mode_helper.dart';

/// 电视上同一条提示同时显示在两个一样大的页面上，两页的提示条离上边不一样远
/// （日志页放在页头下面，别的页和页头同一行）。
void main() {
  setUp(() => setTvMode(true));
  tearDown(resetTvMode);

  final toasts = find.byKey(const ValueKey('toast'), skipOffstage: false);

  void useTvView(WidgetTester tester) {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// 这一份胶囊的外层：往上第一个按形状裁剪的层
  RenderPhysicalShape outerOf(Element toast) {
    RenderObject? node = toast.renderObject;
    while (node is! RenderPhysicalShape) {
      node = node!.parent;
    }
    return node;
  }

  /// 每一份胶囊都完整地在自己那一份外层的裁剪路径里
  void expectAllWhole(WidgetTester tester) {
    for (final element in toasts.evaluate()) {
      final box = element.renderObject! as RenderBox;
      final outer = outerOf(element);
      final rect = box.localToGlobal(Offset.zero, ancestor: outer) & box.size;
      final clip = outer.clipper!.getClip(outer.size);
      for (final (where, point) in [
        ('左上', rect.topLeft + const Offset(1, 1)),
        ('右上', rect.topRight + const Offset(-1, 1)),
        ('左下', rect.bottomLeft + const Offset(1, -1)),
        ('右下', rect.bottomRight + const Offset(-1, -1)),
      ]) {
        expect(clip.contains(point), isTrue, reason: '离上 ${rect.top} 的胶囊$where角被外层裁掉');
      }
    }
  }

  Widget page({double? top}) {
    const body = Scaffold(body: SizedBox.expand());
    return top == null ? body : TvToastTop(top: top, child: body);
  }

  const below = TvStyle.headerHeight + 4;

  for (final lowerFirst in [false, true]) {
    testWidgets('两个一样大的页面、提示条离上边不一样远：两份胶囊都完整（${lowerFirst ? '低的在前' : '高的在前'}）', (tester) async {
      useTvView(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Stack(
            children: [
              page(top: lowerFirst ? below : null),
              page(top: lowerFirst ? null : below),
            ],
          ),
        ),
      );
      SnackBarUtil.show('示例订阅已更新');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(toasts, findsNWidgets(2));
      expect({for (final e in toasts.evaluate()) (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy}, {TvStyle.pageTop, below});
      expectAllWhole(tester);
      await tester.pump(const Duration(seconds: 13));
      await tester.pump();
    });
  }

  testWidgets('提示条还在时打开提示条放得更低的页面：换页途中和换完以后，胶囊都完整', (tester) async {
    useTvView(tester);
    await tester.pumpWidget(
      MaterialApp(theme: lightTheme, scaffoldMessengerKey: scaffoldMessengerKey, home: page()),
    );
    SnackBarUtil.show('示例订阅已更新');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    unawaited(
      tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => page(top: below))),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expectAllWhole(tester);
    }
    expect(toasts, findsWidgets);
    await tester.pump(const Duration(seconds: 13));
    await tester.pump();
  });
}

import 'dart:io';

import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面上汉字的细处：输入框的占位字上下居中；标题里「」」后面的问号不隔开一整个字；滚动条看得见。
/// 用随包的 CsSansSC 量（单独一个文件，不影响别的测试）。
void main() {
  setUpAll(() async {
    Future<ByteData> f(String name) async => ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
    // 主题里的汉字字体是哪一个跟着跑测试的机器走：都换成随包的这一份
    for (final name in ['CsSansSC', 'PingFang SC', 'Noto Sans CJK SC']) {
      await (FontLoader(name)..addFont(f('CsSansSC-400.ttf'))..addFont(f('CsSansSC-700.ttf'))).load();
    }
    await (FontLoader('RobotoFlex')..addFont(f('RobotoFlex-400.ttf'))..addFont(f('RobotoFlex-700.ttf'))).load();
  });

  Future<void> desktop(WidgetTester tester, Widget child, Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(kDesktopTextScale)),
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      );
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('搜索框：汉字的占位字，墨迹中心落在框的中线上', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    // 占位字的基线在框的中线下面多少
    Future<double> below(String hint) async {
      late double d;
      await desktop(
        tester,
        SizedBox(width: 300, child: SearchBox(controller: controller, hint: hint, dense: true, onChanged: (_) {})),
        () async {
          final p = tester.renderObject<RenderParagraph>(
            find.descendant(of: find.text(hint), matching: find.byType(RichText)).first,
          );
          final top = MatrixUtils.transformPoint(p.getTransformTo(null), Offset.zero).dy;
          final base = p.getDryBaseline(p.constraints, TextBaseline.alphabetic)!;
          d = top + base - tester.getCenter(find.byType(SearchBox)).dy;
        },
      );
      return d;
    }

    // CsSansSC 里汉字墨迹的中心在基线上方 0.385 个字号
    expect(await below('搜索节点'), closeTo(0.385 * 13 * kDesktopTextScale, 0.6));
    // Roboto Flex 大写字母高 0.711 个字号，中心在基线上方一半
    expect(await below('Search'), closeTo(0.711 / 2 * 13 * kDesktopTextScale, 0.3));
  });

  testWidgets('标题里「」」后面紧跟着问号：两个标点之间不空出半个字以上', (tester) async {
    Future<double> gap(String title) async {
      late double width;
      await desktop(tester, DesktopPanel(name: 'x', title: title), () async {
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(title), matching: find.byType(RichText)).first,
        );
        Rect box(int i) => p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first.toRect();
        final q = title.length - 1;
        width = box(q).left - box(q - 1).left;
      });
      return width;
    }

    // 前一个字占多宽：普通的字一整个，「」」只占半个
    expect(await gap('放弃添加？'), closeTo(20 * kDesktopTextScale, 0.5));
    expect(await gap('删除「备用订阅」？'), closeTo(10 * kDesktopTextScale, 0.5));
  });

  for (final brightness in Brightness.values) {
    testWidgets('滚动条：鼠标停在上面时和内容面分得开（$brightness）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      late ThemeData theme;
      try {
        theme = appTheme(brightness, connected: false);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      final tone = theme.extension<AppTone>()!;
      final sheet = DesktopLook.sheet(tone, brightness);
      double contrast(Set<WidgetState> states) {
        final c = Color.alphaBlend(theme.scrollbarTheme.thumbColor!.resolve(states)!, sheet).computeLuminance();
        final s = sheet.computeLuminance();
        return c > s ? (c + 0.05) / (s + 0.05) : (s + 0.05) / (c + 0.05);
      }

      expect(contrast({WidgetState.hovered}), greaterThanOrEqualTo(3));
      expect(contrast({WidgetState.dragged}), greaterThanOrEqualTo(contrast({WidgetState.hovered})));
      expect(contrast({}), greaterThan(1.5), reason: '滚动时出现的那一条也要看得见');
    });
  }
}

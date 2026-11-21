import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 键盘焦点的样子按平台分：鼠标操作的平台有自己的描边和焦点框颜色，触控的平台不跟着变。
///
/// 主题按（明暗，是否已连接）缓存，建的时候就定了平台：两个平台的用例各用一组没用过的参数。
void main() {
  const radius = BorderRadius.all(Radius.circular(8));

  /// 画一块能点的 [Tile]，返回它交给 [Pressable] 的焦点框颜色。
  Future<Color?> focusColorOf(WidgetTester tester, ThemeData theme, {Color? Function(AppTone tone)? color}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Tile(
              radius: radius,
              selected: true,
              color: color?.call(AppTone.of(context)),
              onTap: () {},
              child: const Text('node-a'),
            ),
          ),
        ),
      ),
    );
    return tester.widget<Pressable>(find.byType(Pressable)).focusColor;
  }

  testWidgets('触控的平台：实心按钮聚焦时不加描边；Tile 不指定焦点框的颜色（由 Pressable 按选中与否决定）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final theme = appTheme(Brightness.light, connected: false);
      final side = theme.filledButtonTheme.style!.side?.resolve({WidgetState.focused});
      expect(side, isNull, reason: '触控的平台上实心按钮聚焦时多了一圈描边：$side');

      expect(await focusColorOf(tester, theme), isNull, reason: '选中、没有指定底色的 Tile 在触控的平台上指定了焦点框颜色');
      expect(
        await focusColorOf(tester, theme, color: (tone) => tone.sel),
        isNull,
        reason: '实心深蓝的 Tile 在触控的平台上指定了焦点框颜色',
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：实心按钮聚焦时有一圈反色的边；Tile 的焦点框按实际的底色选', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final theme = appTheme(Brightness.light, connected: true);
      final tone = AppTone.resolve(Brightness.light, connected: true);
      final style = theme.filledButtonTheme.style!;
      expect(style.side?.resolve({WidgetState.focused}), BorderSide(color: tone.onSel, width: 2));
      expect(style.side?.resolve({}), isNull);

      // 选中但底不是深蓝的行：深蓝的焦点框；实心深蓝的块：反色的焦点框
      expect(await focusColorOf(tester, theme), tone.sel);
      expect(await focusColorOf(tester, theme, color: (tone) => tone.sel), tone.onSel);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

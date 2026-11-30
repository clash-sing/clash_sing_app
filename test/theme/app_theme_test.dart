import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 主题测试：状态色在浅色、深色两套主题的卡片底色上都看得清。
/// 这些颜色用来画延迟圆点、信号格和连接按钮，属于图形元素，
/// 按 WCAG 非文字对比度的下限 3:1 检查。
void main() {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  for (final (name, theme) in [('浅色', lightTheme), ('深色', darkTheme)]) {
    test('$name主题：延迟档位色与已连接色在卡片底色上的对比度不低于 3:1', () {
      final colors = theme.extension<AppColors>()!;
      final surface = theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow;
      final swatches = {
        'latencyLow': colors.latencyLow,
        'latencyMedium': colors.latencyMedium,
        'latencyHigh': colors.latencyHigh,
        'connected': colors.connected,
      };
      for (final entry in swatches.entries) {
        expect(
          contrast(entry.value, surface),
          greaterThanOrEqualTo(3.0),
          reason: '$name主题的 ${entry.key} 对比度不足',
        );
      }
    });
  }

  test('延迟三档颜色互不相同', () {
    for (final theme in [lightTheme, darkTheme]) {
      final c = theme.extension<AppColors>()!;
      expect({c.latencyLow, c.latencyMedium, c.latencyHigh}.length, 3);
    }
  });
}

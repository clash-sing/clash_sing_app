import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/tv_mode_helper.dart';

/// 新界面只给手机（和共用手机页面的桌面）。TV 的形态和交互不一样、没有专门验证过，
/// 所以 TV 保持开发分支原来的主题和提示条，不跟着变。
void main() {
  group('TV 的主题是原来那一套', () {
    test('配色由种子色生成，不带新界面的色调表，字体不是 Roboto Flex', () {
      for (final (theme, brightness) in [(tvLightTheme, Brightness.light), (tvDarkTheme, Brightness.dark)]) {
        final seeded = ColorScheme.fromSeed(seedColor: const Color(0xFF051A48), brightness: brightness);
        expect(theme.colorScheme.primary, seeded.primary);
        expect(theme.colorScheme.primaryContainer, seeded.primaryContainer);
        expect(theme.colorScheme.surfaceContainerHigh, seeded.surfaceContainerHigh);
        // 节点页用 primaryContainer 标「已选中」，聚焦的卡片底色是 surfaceContainerHigh：两者要分得开
        expect(theme.colorScheme.primaryContainer, isNot(theme.colorScheme.surfaceContainerHigh));
        expect(theme.extension<AppTone>(), isNull);
        expect(theme.textTheme.bodyMedium?.fontFamily, isNot('RobotoFlex'));
      }
    });

    test('themesFor：TV 用原来那一套，其它形态用新的', () {
      expect(themesFor(isTv: true), (tvLightTheme, tvDarkTheme));
      expect(themesFor(isTv: false), (lightTheme, darkTheme));
    });
  });

  group('TV 的提示条是原来的样子', () {
    setUp(() => setTvMode(true));
    tearDown(resetTvMode);

    testWidgets('出错的提示：系统的 SnackBar、errorContainer 底色、固定 4 秒', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: tvLightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      SnackBarUtil.showError('出错了');
      await tester.pump();
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, tvLightTheme.colorScheme.errorContainer);
      expect(bar.duration, const Duration(seconds: 4));
      expect(bar.content, isA<Text>());
    });
  });
}

import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/tv_mode_helper.dart';

/// TV 和手机用同一套视觉语言：同一张色调表、同一种字体、同一种提示条。
/// TV 只在尺寸（字大一号、焦点框）和留给阅读的时间上不同。
void main() {
  group('TV 的主题和手机同一套', () {
    test('带同一张色调表和同一种字体', () {
      for (final (tv, phone) in [(tvLightTheme, lightTheme), (tvDarkTheme, darkTheme)]) {
        expect(tv.extension<AppTone>(), isNotNull);
        expect(tv.extension<AppTone>()!.sel, phone.extension<AppTone>()!.sel);
        expect(tv.extension<AppTone>()!.page, phone.extension<AppTone>()!.page);
        expect(tv.colorScheme.primary, phone.colorScheme.primary);
        expect(tv.textTheme.bodyMedium?.fontFamily, phone.textTheme.bodyMedium?.fontFamily);
      }
    });

    test('已连接时整套配色换成品牌蓝（和手机一样）', () {
      for (final brightness in Brightness.values) {
        final idle = tvTheme(brightness, connected: false).extension<AppTone>()!;
        final on = tvTheme(brightness, connected: true).extension<AppTone>()!;
        expect(on.page, isNot(idle.page));
      }
    });

    test('焦点不靠框架的高亮色表示：组件自己画焦点框', () {
      for (final theme in [tvLightTheme, tvDarkTheme]) {
        expect(theme.focusColor.a, 0);
        expect(theme.hoverColor.a, 0);
      }
    });

    test('对话框描一道边：压暗的页面上，对话框和背后的块颜色太近，看不出边界（不用阴影）', () {
      for (final brightness in Brightness.values) {
        for (final connected in [false, true]) {
          final theme = tvTheme(brightness, connected: connected);
          final shape = theme.dialogTheme.shape as RoundedRectangleBorder;
          expect(shape.side.width, greaterThan(0));
          expect(shape.side.color, theme.extension<AppTone>()!.bar);
          expect(theme.dialogTheme.elevation, 0);
        }
      }
    });

    test('themesFor：TV 用 TV 那一套，其它形态用手机那一套', () {
      expect(themesFor(isTv: true), (tvLightTheme, tvDarkTheme));
      expect(themesFor(isTv: false), (lightTheme, darkTheme));
    });
  });

  group('TV 的提示条：和手机同一种胶囊，留得更久', () {
    setUp(() => setTvMode(true));
    tearDown(resetTvMode);

    testWidgets('出错的提示：胶囊、悬浮在底边上方、按字数留够读的时间', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: tvLightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      const message = '出错了';
      SnackBarUtil.showError(message);
      await tester.pump();
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.duration, SnackBarUtil.tvReadTime(message, error: true));
      expect(bar.duration, greaterThan(const Duration(seconds: 4)));
      expect(find.byKey(const ValueKey('toast')), findsOneWidget);
      expect(find.byKey(const ValueKey('toast-error-mark')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 13));
    });

    test('留多久：最少 5 秒，长句加长，最多 12 秒；出错的多留', () {
      expect(SnackBarUtil.tvReadTime('好'), const Duration(seconds: 5));
      expect(SnackBarUtil.tvReadTime('好' * 200), const Duration(seconds: 12));
      final plain = SnackBarUtil.tvReadTime('订阅更新失败，请检查网络后重试');
      final error = SnackBarUtil.tvReadTime('订阅更新失败，请检查网络后重试', error: true);
      expect(error, greaterThan(plain));
    });
  });
}

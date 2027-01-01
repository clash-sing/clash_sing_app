import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/app_update_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 深色主题里的底部面板和更新弹窗：底色和压暗的页面分得开，里面的拼块跟着亮一档。
void main() {
  Future<BuildContext> host(WidgetTester tester, Brightness brightness, {bool connected = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(brightness, connected: connected).copyWith(platform: defaultTargetPlatform),
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
      ),
    );
    return tester.element(find.byKey(const ValueKey('home')));
  }

  Color surface(WidgetTester tester, Type of) =>
      tester.widget<Material>(find.descendant(of: find.byType(of), matching: find.byType(Material)).first).color!;

  final opens = <String, void Function(BuildContext)>{
    '确认': (c) => showConfirmSheet(c, title: '标题', message: '说明', confirmLabel: '删除'),
    '选项': (c) => showChoiceSheet<int>(c, title: '标题', options: const [(0, '甲'), (1, '乙')], selected: 0),
    '面板': (c) => showPanelSheet<void>(
      c,
      builder: (context) => Tile(
        radius: BorderRadius.zero,
        color: AppTone.of(context).card,
        onTap: () {},
        child: const Text('甲'),
      ),
    ),
    '不写颜色的拼块': (c) => showTouchSheet<void>(
      c,
      builder: (_) => Tile(radius: BorderRadius.zero, onTap: () {}, child: const Text('甲')),
    ),
  };

  /// 画出来的拼块底色（不写颜色时由主题给，看 `Tile.color` 看不出来）。
  Set<Color?> painted(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(find.descendant(of: find.byType(Tile), matching: find.byType(DecoratedBox)))
      .map((b) => (b.decoration as BoxDecoration).color)
      .toSet();

  for (final MapEntry(key: name, value: open) in opens.entries) {
    for (final connected in [false, true]) {
      testWidgets('$name，深色${connected ? '已连接' : '未连接'}：面板是底部栏那一档的颜色，里面的拼块再亮一档', (tester) async {
        final tone = AppTone.resolve(Brightness.dark, connected: connected);
        open(await host(tester, Brightness.dark, connected: connected));
        await tester.pumpAndSettle();
        expect(surface(tester, BottomSheet), tone.bar);
        final tiles = painted(tester);
        expect(tiles, contains(tone.sheet(Brightness.dark).card));
        expect(tiles, isNot(contains(tone.card)));
      });
    }

    testWidgets('$name，浅色：不变', (tester) async {
      final tone = AppTone.resolve(Brightness.light, connected: true);
      open(await host(tester, Brightness.light));
      await tester.pumpAndSettle();
      expect(surface(tester, BottomSheet), tone.page);
      expect(painted(tester), contains(tone.card));
    });
  }

  testWidgets('危险的确认，深色：红块上的字还是页面底色那样的深色，不跟着面板变蓝', (tester) async {
    showConfirmSheet(
      await host(tester, Brightness.dark),
      title: '标题',
      confirmLabel: '删除',
      destructive: true,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('删除')).style!.color,
      AppTone.resolve(Brightness.dark, connected: true).page,
    );
  });

  testWidgets('更新弹窗，深色：和底部面板同一个底色', (tester) async {
    final context = await host(tester, Brightness.dark);
    showDialog<void>(
      context: context,
      builder: (_) => const AppUpdateDialog(tag: 'v9.9.9', message: 'x', downloadUrl: 'https://example.com'),
    );
    await tester.pumpAndSettle();
    expect(surface(tester, AlertDialog), AppTone.resolve(Brightness.dark, connected: true).bar);
  });

  test('电视的对话框底色不变', () {
    expect(tvDarkTheme.dialogTheme.backgroundColor, AppTone.resolve(Brightness.dark, connected: false).page);
  });
}

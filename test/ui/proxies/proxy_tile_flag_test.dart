import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台的节点行：名字开头的国旗单独一格。Windows 上这一格画随包的图（见 FlagBadge）。
void main() {
  Future<void> pump(WidgetTester tester, String name) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 420,
                child: ProxyTile(
                  name: name,
                  delay: 120,
                  tested: true,
                  radius: const BorderRadius.all(Radius.circular(8)),
                  dense: true,
                  type: 'Shadowsocks',
                  onTap: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('名字开头的国旗单独一格，17 号；Windows 上画成随包的图', (tester) async {
    await pump(tester, '🇯🇵 node-a 01 | 示例');
    final badge = tester.widget<FlagBadge>(find.descendant(of: find.byType(ProxyTile), matching: find.byType(FlagBadge)));
    expect(badge.flag, '🇯🇵');
    expect(badge.fontSize, 17);
    final image = tester.widget<Image>(find.descendant(of: find.byType(FlagBadge), matching: find.byType(Image)));
    expect((image.image as AssetImage).assetName, 'assets/flags/jp.png');
    // 名字里不再重复国旗
    expect(find.textContaining('node-a 01', findRichText: true), findsWidgets);
    expect(find.textContaining('🇯🇵 node-a', findRichText: true), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('名字里没有国旗：不留这一格', (tester) async {
    await pump(tester, 'node-a 01 | 示例');
    expect(find.byType(FlagBadge), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

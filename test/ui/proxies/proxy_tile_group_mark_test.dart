import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台的节点行：嵌套的代理组名字前面有一个小方块，和节点分开。多列的格子里也一样。
void main() {
  Future<void> pump(WidgetTester tester, {required bool compact, required bool isGroup}) async {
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
                width: compact ? 220 : 420,
                child: ProxyTile(
                  name: isGroup ? '自动选择' : 'node-a',
                  delay: 120,
                  tested: true,
                  radius: const BorderRadius.all(Radius.circular(8)),
                  dense: true,
                  compact: compact,
                  isGroup: isGroup,
                  type: isGroup ? 'urltest' : 'shadowsocks',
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

  final mark = find.byWidgetPredicate((w) => w is Container && w.constraints == BoxConstraints.tight(const Size(7, 7)));

  for (final compact in [false, true]) {
    final where = compact ? '多列的格子' : '单列的行';
    testWidgets('$where：嵌套的代理组前面有小方块', (tester) async {
      await pump(tester, compact: compact, isGroup: true);
      expect(mark, findsOneWidget);
      expect(tester.getRect(mark).right, lessThan(tester.getRect(find.text('自动选择', findRichText: true)).left));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('$where：节点前面没有', (tester) async {
      await pump(tester, compact: compact, isGroup: false);
      expect(mark, findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}

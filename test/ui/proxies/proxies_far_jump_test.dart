import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 鼠标操作的平台上单列的节点表：一次跳很远只排看得见的那些行，每一行的样子不变。
void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux});
  late ProxiesScrollRig rig;

  setUp(() {
    SettingsStorage.mockInit();
    SettingsStorage().proxiesViewMode = 1;
    rig = ProxiesScrollRig();
  });

  testWidgets('跳到中间、跳回开头、换到别的组再回来，都只排一两屏的行', (tester) async {
    await rig.open(tester, {'proxy': nodes(5000), 'second': nodes(3)});
    final position = nodePosition(tester);
    final built = <String, int>{};
    position.jumpTo(position.maxScrollExtent / 2);
    await tester.pump();
    built['跳到中间'] = rig.takeBuilt();
    position.jumpTo(0);
    await tester.pump();
    built['跳回开头'] = rig.takeBuilt();
    position.jumpTo(position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    await tester.tap(find.text('second'));
    await tester.pumpAndSettle();
    rig.takeBuilt();
    await tester.tap(find.text('proxy'));
    await tester.pump();
    built['换组回来'] = rig.takeBuilt();
    expect(built.values, everyElement(lessThan(80)), reason: '$built');
  }, variant: desktop);

  for (final scale in [1.0, 1.25, 1.5, 2.25]) {
    testWidgets('系统字号 $scale 倍：每一行一样高，隔 2，头尾不多留也不少留', (tester) async {
      await rig.open(
        tester,
        {
          'proxy': [
            ('🇭🇰 香港 01 | IEPL', 88),
            ('自动选择', 0),
            ('一个很长很长很长很长很长很长很长很长很长很长很长很长很长很长很长很长的名字', 0),
            ...nodes(40, (i) => i * 100),
          ],
          '自动选择': nodes(2),
        },
        textScale: scale,
      );
      // 默认字号（系统字号的 1.1 倍）和更小时 40，再大跟着长，最多到 1.6 倍字号，取整数
      final height = (40 * (scale / 1.1).clamp(1.0, 1.6 / 1.1)).roundToDouble();
      final view = tester.getRect(nodeList);
      final rows = [for (final e in find.byType(ProxyTile).evaluate()) tester.getRect(find.byWidget(e.widget))];
      expect(rows.first.top, view.top);
      for (var i = 0; i < rows.length; i++) {
        expect(rows[i].height, closeTo(height, 0.01), reason: '第 $i 行');
        expect(rows[i].top, closeTo(view.top + i * (height + 2), 0.01), reason: '第 $i 行');
      }
      final position = nodePosition(tester);
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(position.maxScrollExtent, closeTo(43 * height + 42 * 2 + 16 - view.height, 0.01));
    }, variant: desktop);
  }
}

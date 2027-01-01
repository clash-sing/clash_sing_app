import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'proxies_scroll_rig.dart';

/// 手机上一排组标签和下面节点之间的空：系统字号调大时不跟着变大。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('字号 1 倍、1.3 倍、2 倍：组名和第一排节点之间的空差不多', (tester) async {
    final gaps = <double>[];
    for (final scale in [1.0, 1.3, 2.0]) {
      await tester.pumpWidget(const SizedBox());
      await ProxiesScrollRig().open(
        tester,
        {'proxy': [for (var i = 0; i < 20; i++) ('node-$i', 40)]},
        size: const Size(411, 900),
        textScale: scale,
        shell: false,
      );
      await tester.pumpAndSettle();
      final tabs = find.byKey(const ValueKey('proxies-group-tabs'));
      final name = tester.getRect(find.descendant(of: tabs, matching: find.text('proxy')).first);
      gaps.add(tester.getRect(find.byType(ProxyTile).first).top - name.bottom);
    }
    expect(gaps[1], closeTo(gaps[0], 5), reason: '$gaps');
    expect(gaps[2], closeTo(gaps[0], 5), reason: '$gaps');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、没连接：「连接后使用」后面的节点名和节点列表一个写法，
/// 「|」前面的名字加粗，后面的说明淡色，不写竖线。
void main() {
  setUp(SettingsStorage.mockInit);

  Future<TextSpan> idleLine(WidgetTester tester, String node) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 700);
    addTearDown(tester.view.reset);
    SettingsStorage.instance.rememberLast(profileId: 1, node: node, group: 'proxy');
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(const VpnState());
    await tester.pump();
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return tester.widget<Text>(find.byKey(const ValueKey('home-idle-node'))).textSpan! as TextSpan;
  }

  List<TextSpan> spans(TextSpan root) {
    final out = <TextSpan>[];
    root.visitChildren((span) {
      if (span is TextSpan && span != root) out.add(span);
      return true;
    });
    return out;
  }

  testWidgets('名字带说明：名字加粗，说明淡色，不写竖线', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final line = await idleLine(tester, 'node-a | 示例说明');
      final tone = AppTone.of(tester.element(find.byKey(const ValueKey('home-idle-node'))));
      expect(line.toPlainText(), isNot(contains('|')));
      final parts = spans(line);
      final name = parts.singleWhere((s) => s.text?.trim() == 'node-a');
      expect(name.style?.fontWeight, FontWeight.w600);
      expect(name.style?.color, tone.ink);
      final note = parts.singleWhere((s) => s.text?.trim() == '示例说明');
      expect(note.style?.fontWeight, isNot(FontWeight.w600));
      final base = tester.widget<Text>(find.byKey(const ValueKey('home-idle-node'))).style;
      expect(note.style?.color ?? base?.color, tone.mut);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('名字不带说明：只有加粗的名字', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final line = await idleLine(tester, 'node-a');
      final parts = spans(line);
      expect(parts.map((s) => s.text?.trim()), ['node-a']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

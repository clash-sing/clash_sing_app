import 'dart:ui' show Tristate;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台的连接开关：连接失败时读屏读得到失败（窄侧栏里没有状态词，只有开关）；
/// 名称仍是「连接」，别的阶段读法不变。
void main() {
  Future<SemanticsNode> pump(WidgetTester tester, ConnectionPhase phase, {bool enabled = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Center(child: ConnectSwitch(phase: phase, enabled: enabled, onTap: () {})),
        ),
      ),
    );
    await tester.pump();
    return tester.getSemantics(find.byType(ConnectSwitch));
  }

  testWidgets('连接失败：读屏的值写着连接失败，名称仍是连接，开关是关', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      final node = await pump(tester, ConnectionPhase.failed);
      expect(node.value, contains('连接失败'), reason: '连接失败时开关的读屏应当读到失败');
      expect(node.label, '连接');
      final data = node.getSemanticsData();
      expect(data.flagsCollection.isToggled, Tristate.isFalse);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      expect(data.flagsCollection.isLiveRegion, isFalse, reason: '只加值，不主动播报（宽侧栏的状态词已经播报一次）');
    } finally {
      handle.dispose();
    }
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('没连接、已连接、正在连接：没有失败的值，读法不变', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      for (final (phase, label) in [
        (ConnectionPhase.idle, '连接'),
        (ConnectionPhase.connected, '断开'),
        (ConnectionPhase.connecting, '取消连接'),
      ]) {
        final node = await pump(tester, phase);
        expect(node.value, isEmpty, reason: '$phase');
        expect(node.label, label, reason: '$phase');
      }
    } finally {
      handle.dispose();
    }
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('没有订阅（不是开关）：不加失败的值', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      final node = await pump(tester, ConnectionPhase.failed, enabled: false);
      expect(node.value, isEmpty);
      expect(node.label, '添加订阅');
    } finally {
      handle.dispose();
    }
  }, variant: TargetPlatformVariant.desktop());
}

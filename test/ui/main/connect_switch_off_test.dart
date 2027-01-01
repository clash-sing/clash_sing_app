import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 点断开时轨道很快变灰：深蓝还在往下退，开关先说「关了」。
void main() {
  Future<void> show(WidgetTester tester, ConnectionPhase phase) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false),
      locale: const Locale('zh'),
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      home: Center(child: ConnectSwitch(phase: phase, onTap: () {})),
    ),
  );

  Color track(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byKey(const ValueKey('connect-switch-track')), matching: find.byType(DecoratedBox)).first,
    );
    return (box.decoration as ShapeDecoration).color!;
  }

  testWidgets('断开：轨道 120 毫秒内变成灰的', (tester) async {
    await show(tester, ConnectionPhase.idle);
    final grey = track(tester);
    await show(tester, ConnectionPhase.connected);
    await tester.pump(const Duration(seconds: 1));
    expect(track(tester), isNot(grey));
    await show(tester, ConnectionPhase.disconnecting);
    await tester.pump(const Duration(milliseconds: 60));
    expect(track(tester), isNot(grey));
    await tester.pump(const Duration(milliseconds: 60));
    expect(track(tester), grey);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
}

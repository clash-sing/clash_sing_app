import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 没连接时点了要连接才能用的东西：让电源键鼓一下，不弹一条提示挡着屏幕。
void main() {
  Future<BuildContext> pumpApp(WidgetTester tester, {required bool still, bool inShell = true}) async {
    late BuildContext captured;
    final child = Builder(
      builder: (context) {
        captured = context;
        return const SizedBox.expand();
      },
    );
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: MaterialApp(
          theme: lightTheme,
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: inShell ? MobileShellScope(child: child) : child),
        ),
      ),
    );
    return captured;
  }

  List<String> listenAnnouncements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
      final map = (message as Map).cast<String, dynamic>();
      if (map['type'] == 'announce') said.add(((map['data'] as Map)['message']) as String);
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    return said;
  }

  testWidgets('开着动画：电源键鼓一下，给读屏播报一句，不弹提示', (tester) async {
    final said = listenAnnouncements(tester);
    var nudged = 0;
    void onNudge() => nudged++;
    powerNudge.addListener(onNudge);
    addTearDown(() => powerNudge.removeListener(onNudge));
    final context = await pumpApp(tester, still: false);
    hintPower(context, '按右下角的电源键连接');
    await tester.pump();
    expect(nudged, 1);
    expect(said, ['按右下角的电源键连接']);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('系统关了动画（鼓一下看不到）：把这句话写出来', (tester) async {
    final context = await pumpApp(tester, still: true);
    hintPower(context, '按右下角的电源键连接');
    await tester.pump();
    expect(find.text('按右下角的电源键连接'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('不在手机主框架里（宽屏：电源键在主页，别的页上看不到它鼓）：写一句「请先启动代理服务」，不说「右下角」', (tester) async {
    final context = await pumpApp(tester, still: false, inShell: false);
    hintPower(context, '按右下角的电源键连接');
    await tester.pump();
    expect(find.text('按右下角的电源键连接'), findsNothing);
    expect(find.text(S.of(context).startProxyFirst), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}

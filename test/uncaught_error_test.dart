import 'package:clash_sing_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('没有被捕获的异常：不把原文弹给用户', (tester) async {
    await tester.pumpWidget(
      MaterialApp(scaffoldMessengerKey: scaffoldMessengerKey, home: const Scaffold(body: Text('页面'))),
    );
    expect(onUncaughtError(StateError('boom'), StackTrace.empty), isTrue);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('boom'), findsNothing);
    expect(find.text('页面'), findsOneWidget);
  });
}

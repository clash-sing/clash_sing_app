import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// App 切到后台，期间做 [meanwhile]，再回到前台。
Future<void> backgroundAndBack(WidgetTester tester, void Function() meanwhile) async {
  addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
  for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  meanwhile();
  for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
  await tester.pump();
}

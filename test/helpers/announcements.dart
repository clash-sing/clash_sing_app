import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记下交给读屏播报的每一句（`SemanticsService.sendAnnouncement`）。
List<String> recordAnnouncements(WidgetTester tester) {
  final said = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
    final map = message as Map<dynamic, dynamic>;
    if (map['type'] == 'announce') said.add((map['data'] as Map<dynamic, dynamic>)['message'] as String);
  });
  addTearDown(() => messenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
  return said;
}

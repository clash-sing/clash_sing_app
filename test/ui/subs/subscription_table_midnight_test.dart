import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/subscription_row_harness.dart';

/// 鼠标操作的平台的订阅表：应用一直开着、过了零点，「今天」要跟着变成日期。
void main() {
  tearDown(() => SubscriptionTableRow.clock = DateTime.now);

  testWidgets('过了零点：昨天更新的不再写「今天」', (tester) async {
    var now = DateTime(2026, 3, 5, 23, 59, 30);
    SubscriptionTableRow.clock = () => now;
    await pumpSubscriptionRow(
      tester,
      entry: ProfileEntry(
        id: 0,
        userOrder: 0,
        name: kRowName,
        url: 'https://example.com/sub',
        lastUpdated: DateTime(2026, 3, 5, 20, 24),
      ),
    );
    expect(find.textContaining('今天 20:24'), findsOneWidget);

    now = DateTime(2026, 3, 6, 0, 0, 30);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('今天'), findsNothing);
    expect(find.textContaining('03-05 20:24'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

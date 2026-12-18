import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'web_import_page_tv_harness.dart';

/// 等待手机提交时的倒计时：按已经过去的时间算。应用被系统冻结一段时间，漏掉的回调不补，
/// 系统的计时器只把漏掉的次数算进下一次回调的 tick；显示的剩余时间要和真正的期限一致。
void main() {
  testWidgets('漏掉 60 次回调以后：剩余时间按真正过去的时间写，到期照样转超时', (tester) async {
    final freeze = _Freeze();
    await runZoned(() async {
      final page = await pumpWebImportTv(tester);
      final l10n = page.l10n(tester);
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text(l10n.tvImportWaitingFor('4:59')), findsOneWidget);

      freeze.on = true;
      await tester.pump(const Duration(seconds: 60));
      freeze.on = false;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(l10n.tvImportWaitingFor('3:58')), findsOneWidget, reason: '剩余时间没有算上漏掉的回调');

      await tester.pump(const Duration(seconds: 238));
      expect(find.text(l10n.webImportTimeout), findsOneWidget);
    }, zoneSpecification: freeze.zone);
  });

  testWidgets('正常走时每秒减 1；超时后重试重新从 5:00 开始', (tester) async {
    final page = await pumpWebImportTv(tester);
    final l10n = page.l10n(tester);
    await tester.pump(const Duration(milliseconds: 700));
    for (final left in ['4:59', '4:58', '4:57']) {
      expect(find.text(l10n.tvImportWaitingFor(left)), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(minutes: 5));
    expect(find.text(l10n.webImportTimeout), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.tvImportWaitingFor('5:00')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(l10n.tvImportWaitingFor('4:59')), findsOneWidget);
  });
}

/// 周期计时器在 [on] 期间照常走时、但不回调：和系统冻结应用时一样，漏掉的次数只算进 tick。
class _Freeze {
  bool on = false;

  late final ZoneSpecification zone = ZoneSpecification(
    createPeriodicTimer: (self, parent, zone, period, callback) => parent.createPeriodicTimer(zone, period, (timer) {
      if (!on) callback(timer);
    }),
  );
}

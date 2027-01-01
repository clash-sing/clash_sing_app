import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime(2026, 3, 5, 20, 30);
  final zh = lookupS(const Locale('zh'));
  final en = lookupS(const Locale('en'));

  test('上次更新的短写法：今天只写时刻，今年写到月日和时刻，更早的只写日期', () {
    expect(updatedShort(zh, DateTime(2026, 3, 5, 8, 5), now: now), '今天 08:05');
    expect(updatedShort(en, DateTime(2026, 3, 5, 8, 5), now: now), 'Today 08:05');
    expect(updatedShort(zh, DateTime(2026, 3, 4, 23, 59), now: now), '03-04 23:59');
    expect(updatedShort(zh, DateTime(2025, 12, 31, 9, 12), now: now), '2025-12-31');
  });

  test('没有更新过：「—」', () {
    expect(updatedShort(zh, null, now: now), '—');
  });
}

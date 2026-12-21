import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// 订阅的两格读数：不是每个订阅都有流量上限和到期日。
void main() {
  const gb = 1024 * 1024 * 1024;
  final now = DateTime(2026, 11, 17, 15);

  SubscriptionSummary? of({int? used, int? total, DateTime? expire}) =>
      summarizeSubscription(usedBytes: used, totalBytes: total, expireAt: expire, now: now);

  test('有上限、有到期日：剩余流量和剩余天数', () {
    final s = of(used: (12.7 * gb).round(), total: 100 * gb, expire: DateTime(2027, 3, 1))!;
    expect(s.traffic, TrafficKind.remaining);
    expect(s.trafficNumber, '87.3');
    expect(s.trafficUnit, 'GB');
    expect(s.trafficAlarm, isFalse);
    expect(s.expiry, ExpiryKind.days);
    expect(s.days, 104);
    expect(s.expiryAlarm, isFalse);
  });

  test('剩余不到一成、剩余不到 3 天：报警', () {
    final s = of(used: 96 * gb, total: 100 * gb, expire: DateTime(2026, 11, 19))!;
    expect(s.trafficAlarm, isTrue);
    expect(s.days, 2);
    expect(s.expiryAlarm, isTrue);
  });

  test('剩余不到 1 GB：换成 MB', () {
    final s = of(used: 100 * gb - 512 * 1024 * 1024, total: 100 * gb, expire: DateTime(2027, 3, 1))!;
    expect(s.trafficNumber, '512');
    expect(s.trafficUnit, 'MB');
  });

  test('流量用完', () {
    final s = of(used: 120 * gb, total: 100 * gb, expire: DateTime(2027, 3, 1))!;
    expect(s.traffic, TrafficKind.exhausted);
    expect(s.trafficAlarm, isTrue);
  });

  test('没有流量上限（总量是 0 或没给）：不限', () {
    expect(of(used: 5 * gb, total: 0, expire: DateTime(2027, 3, 1))!.traffic, TrafficKind.unlimited);
    expect(of(used: 5 * gb, expire: DateTime(2027, 3, 1))!.traffic, TrafficKind.unlimited);
  });

  test('没有到期日：长期，不报警', () {
    final s = of(used: 10 * gb, total: 500 * gb)!;
    expect(s.expiry, ExpiryKind.never);
    expect(s.expiryAlarm, isFalse);
  });

  test('今天到期、已到期', () {
    expect(of(used: 0, total: gb, expire: DateTime(2026, 11, 17, 23))!.expiry, ExpiryKind.today);
    final s = of(used: 0, total: gb, expire: DateTime(2026, 11, 14))!;
    expect(s.expiry, ExpiryKind.expired);
    expect(s.expiryAlarm, isTrue);
  });

  test('流量和到期日都没给：没有信息', () {
    expect(of(), isNull);
  });

  test('剩余占多少：0 到 1；用完是 0，没有上限的没有', () {
    expect(of(used: 25 * gb, total: 100 * gb)!.remainingShare, 0.75);
    expect(of(used: 0, total: 100 * gb)!.remainingShare, 1);
    expect(of(used: 120 * gb, total: 100 * gb)!.remainingShare, 0);
    expect(of(used: 5 * gb, total: 0)!.remainingShare, isNull);
  });
}

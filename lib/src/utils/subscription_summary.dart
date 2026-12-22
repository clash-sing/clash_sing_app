/// 流量那一格是哪种情况。
enum TrafficKind { remaining, exhausted, unlimited }

/// 到期那一格是哪种情况。
enum ExpiryKind { days, today, expired, never }

/// 一个订阅的两格读数。文案由界面按语言生成，这里只给数据。
class SubscriptionSummary {
  const SubscriptionSummary({
    required this.traffic,
    required this.trafficNumber,
    required this.trafficUnit,
    required this.trafficAlarm,
    required this.totalText,
    required this.remainingShare,
    required this.expiry,
    required this.days,
    required this.expiryAlarm,
    required this.expireAt,
  });

  final TrafficKind traffic;

  /// 剩余流量的数字和单位（不到 1 GB 时用 MB）。[traffic] 不是 remaining 时为空串。
  final String trafficNumber;
  final String trafficUnit;

  /// 剩余不到一成，或已用完。
  final bool trafficAlarm;

  /// 总量，如「100 GB」；不限量时为空串。
  final String totalText;

  /// 剩余占总量的多少，0 到 1；不限量时为空。
  final double? remainingShare;

  final ExpiryKind expiry;

  /// 剩余天数。[expiry] 不是 days 时为 0。
  final int days;

  /// 剩余不到 3 天、今天到期或已到期。
  final bool expiryAlarm;
  final DateTime? expireAt;
}

/// 剩余不足这个比例时报警。
const double _lowTraffic = 0.1;

/// 剩余不超过这么多天时报警。
const int _fewDays = 3;

/// 汇总一个订阅的流量和到期信息。
///
/// 不是每个订阅都按时计费：总量是 0 或没给，按不限量算；到期日没给，按长期算。
/// 流量和到期日都没给（订阅没有提供这些信息）时返回 null。
SubscriptionSummary? summarizeSubscription({
  int? usedBytes,
  int? totalBytes,
  DateTime? expireAt,
  DateTime? now,
}) {
  final hasTotal = totalBytes != null && totalBytes > 0;
  if (!hasTotal && expireAt == null && (usedBytes ?? 0) == 0) return null;

  var traffic = TrafficKind.unlimited;
  var number = '';
  var unit = '';
  var trafficAlarm = false;
  var totalText = '';
  double? share;
  if (hasTotal) {
    final left = totalBytes - (usedBytes ?? 0);
    totalText = _format(totalBytes);
    share = (left / totalBytes).clamp(0.0, 1.0);
    if (left <= 0) {
      traffic = TrafficKind.exhausted;
      trafficAlarm = true;
    } else {
      traffic = TrafficKind.remaining;
      trafficAlarm = left / totalBytes < _lowTraffic;
      final parts = _format(left).split(' ');
      number = parts[0];
      unit = parts[1];
    }
  }

  var expiry = ExpiryKind.never;
  var days = 0;
  var expiryAlarm = false;
  if (expireAt != null) {
    final today = now ?? DateTime.now();
    // 按日历日相减。用 UTC 的日期来算：本地时间的两个午夜之间在夏令时切换那天只有 23 小时，
    // `inDays` 会少算一天
    final diff = DateTime.utc(expireAt.year, expireAt.month, expireAt.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    if (diff < 0) {
      expiry = ExpiryKind.expired;
      expiryAlarm = true;
    } else if (diff == 0) {
      expiry = ExpiryKind.today;
      expiryAlarm = true;
    } else {
      expiry = ExpiryKind.days;
      days = diff;
      expiryAlarm = diff <= _fewDays;
    }
  }

  return SubscriptionSummary(
    traffic: traffic,
    trafficNumber: number,
    trafficUnit: unit,
    trafficAlarm: trafficAlarm,
    totalText: totalText,
    remainingShare: share,
    expiry: expiry,
    days: days,
    expiryAlarm: expiryAlarm,
    expireAt: expireAt,
  );
}

/// 字节数写成「87.3 GB」「512 MB」这样：GB 及以上留一位小数，MB 及以下取整。
String _format(int bytes) {
  const mb = 1024 * 1024;
  const gb = mb * 1024;
  const tb = gb * 1024;
  if (bytes >= tb) return '${_trim(bytes / tb)} TB';
  if (bytes >= gb) return '${_trim(bytes / gb)} GB';
  if (bytes >= mb) return '${(bytes / mb).round()} MB';
  return '${(bytes / 1024).round()} KB';
}

String _trim(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

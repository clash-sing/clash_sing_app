import 'dart:ui';
import 'package:intl/intl.dart';

extension DateTimeExtension on DateTime {
  String format({String format = DateFormat.YEAR_MONTH_DAY, Locale? locale}) {
    return DateFormat(format, locale?.languageCode).format(this);
  }
  String formatDateTime({String format = DateUtil.yyyyMMddHHmmSS}) {
    return DateFormat(format).format(this);
  }

  /// 到分钟：`2026-11-18 06:30`。给人看「上次更新」用，秒没有用处。
  String formatToMinute() => DateFormat(DateUtil.yyyyMMddHHmm).format(this);
}

class DateUtil {
  static const String yyyyMMdd = 'yyyy-MM-dd';
  static const String yyyyMMddHHmmSS = '$yyyyMMdd HH:mm:ss';
  static const String yyyyMMddHHmm = '$yyyyMMdd HH:mm';

  static String formatDate(int milliseconds, {String format = DateFormat.YEAR_MONTH_DAY, Locale? locale}) {
    final timeStamp = milliseconds.toString().length == 10 ? milliseconds * 1000 : milliseconds;
    return DateTime.fromMillisecondsSinceEpoch(timeStamp).format(format: format, locale: locale);
  }
  static String formatDateTime(int milliseconds, {String format = yyyyMMddHHmmSS}) {
    final timeStamp = milliseconds.toString().length == 10 ? milliseconds * 1000 : milliseconds;
    return DateTime.fromMillisecondsSinceEpoch(timeStamp).formatDateTime(format: format);
  }
}
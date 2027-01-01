import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:flutter_test/flutter_test.dart';

/// 主页网速图背后的数据：最近一段时间每秒的上下行速度。
void main() {
  test('两个网速用同一个单位写（取大的那个的单位）', () {
    expect(pairSpeeds(down: 2621440, up: 225075), ('2.5', '0.2', 'MB'));
    expect(pairSpeeds(down: 512, up: 204800), ('0.5', '200.0', 'KB'));
    expect(pairSpeeds(down: 0, up: 0), ('0', '0', 'B'));
    expect(pairSpeeds(down: 3 * 1024 * 1024 * 1024, up: 1024), ('3.0', '0.0', 'GB'));
    // 到 1000 就进下一个单位：不出现四位整数（「1023.9 KB」写不下，「1024.0 KB」是错的）
    expect(pairSpeeds(down: 1023 * 1024, up: 0), ('1.0', '0.0', 'MB'));
    expect(pairSpeeds(down: 1048570, up: 0), ('1.0', '0.0', 'MB'));
    expect(pairSpeeds(down: 999, up: 0), ('999', '0', 'B'));
    // 四舍五入以后才到 1000 的也进位
    expect(pairSpeeds(down: 1023960, up: 0), ('1.0', '0.0', 'MB'));
  });

  speedCurveTests();

  test('只留最近 60 个；新的在最后', () {
    final samples = SpeedSamples();
    for (var i = 1; i <= 70; i++) {
      samples.add(down: i, up: 0);
    }
    expect(samples.length, 60);
    expect(samples.downAt(0), 11);
    expect(samples.downAt(59), 70);
  });

  test('图的量程跟着这一段里最大的一个走；全是 0 时量程不是 0（不除以零）', () {
    final samples = SpeedSamples();
    expect(samples.peak, greaterThan(0));
    samples.add(down: 300, up: 900);
    samples.add(down: 500, up: 100);
    expect(samples.peak, 900);
  });

  test('清空以后是空的（断开连接时）', () {
    final samples = SpeedSamples()..add(down: 1, up: 1);
    samples.clear();
    expect(samples.length, 0);
  });
}

// —— 曲线用的两个算法 ——
void speedCurveTests() {
  test('量程取整：1、2、5 的倍数；没有流量时是 1 KB', () {
    expect(niceCeiling(0), 1024);
    expect(niceCeiling(900 * 1024), 1024 * 1024);
    expect(niceCeiling(1024 * 1024), 1024 * 1024);
    expect(niceCeiling(3 * 1024 * 1024), 5 * 1024 * 1024);
    expect(niceCeiling(7 * 1024 * 1024), 10 * 1024 * 1024);
    expect(niceCeiling(130 * 1024), 200 * 1024);
  });

  test('平滑：尖峰被削矮但不消失，平的一段保持原样', () {
    expect(smoothSpeed(null, 100), 100);
    expect(smoothSpeed(100, 100), 100);
    final peak = smoothSpeed(0, 1000);
    expect(peak, inExclusiveRange(300, 1000));
    expect(smoothSpeed(peak, 0), inExclusiveRange(0, peak));
  });

  test('侧栏的两个网速：带单位写，用同一个单位', () {
    expect(pairSpeedLabels(down: 3355443, up: 234906), ('3.2 MB/s', '0.2 MB/s'));
    expect(pairSpeedLabels(down: 0, up: 0), ('0 B/s', '0 B/s'));
  });
}

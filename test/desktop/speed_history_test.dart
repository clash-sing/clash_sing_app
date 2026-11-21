import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:flutter_test/flutter_test.dart';

/// 主页网速图背后的数据：最近一段时间每秒的上下行速度。
void main() {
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
    expect(smoothSpeeds(const [100, 100, 100]), [100, 100, 100]);
    final s = smoothSpeeds(const [0, 0, 1000, 0, 0]);
    expect(s[2], inExclusiveRange(300, 1000));
    expect(s[3], greaterThan(0));
    expect(s.length, 5);
  });
}

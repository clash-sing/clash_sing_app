import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:flutter_test/flutter_test.dart';

/// 到期时间由订阅给，可能是任何整数：换算不出日期的当成没有到期时间。
void main() {
  /// DateTime 能表示的最大毫秒数
  const maxMs = 8640000000000000;

  for (final (name, value) in [
    ('int64 最大值', 9223372036854775807),
    ('按纳秒写的时间戳', 1900000000000000000),
    ('刚超出能表示的范围', maxMs + 1),
  ]) {
    test('$name：和没有到期时间一样，不抛错', () {
      expect(() => expiryDate(value), returnsNormally, reason: '到期时间超出 DateTime 的范围');
      expect(expiryDate(value), isNull);
    });
  }

  test('范围内的值照旧：秒、毫秒两种写法是同一天，能表示的最大值也照样换算', () {
    final day = DateTime.utc(2031, 5, 6);
    expect(expiryDate(day.millisecondsSinceEpoch ~/ 1000)!.isAtSameMomentAs(day), isTrue);
    expect(expiryDate(day.millisecondsSinceEpoch)!.isAtSameMomentAs(day), isTrue);
    expect(expiryDate(100000000000)!.millisecondsSinceEpoch, 100000000000000);
    expect(expiryDate(maxMs)!.millisecondsSinceEpoch, maxMs);
  });

  test('没给、0、负数：没有到期时间', () {
    expect(expiryDate(null), isNull);
    expect(expiryDate(0), isNull);
    expect(expiryDate(-1), isNull);
  });
}

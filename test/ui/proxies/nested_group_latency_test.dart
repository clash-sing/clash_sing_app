import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 选中的那一项本身是分组（「自动选择」）时，卡片上写着「→ 最终节点」。
/// 分组这一项自己没有测速记录的话，延迟用最终节点的，不写「--」。
void main() {
  ClientGroupItem item(String tag, {int time = 0, int delay = 0}) =>
      ClientGroupItem(tag: tag, type: 'socks', urlTestTime: time, urlTestDelay: delay);

  test('分组这一项自己有记录：用它自己的', () {
    final r = latencyShownFor(item('auto', time: 5, delay: 60), item('hk-01', time: 9, delay: 72));
    expect((r.time, r.delay), (5, 60));
  });

  test('分组这一项没有记录、最终节点有：用最终节点的', () {
    final r = latencyShownFor(item('auto'), item('hk-01', time: 9, delay: 72));
    expect((r.time, r.delay), (9, 72));
  });

  test('没有最终节点（这一项本身就是节点），或者都没有记录：原样', () {
    expect(latencyShownFor(item('hk-01', time: 3, delay: 40), null).delay, 40);
    expect(latencyShownFor(item('auto'), item('hk-01')).time, 0);
  });
}

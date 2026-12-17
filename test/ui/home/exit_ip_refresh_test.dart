import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 出口 IP 什么时候该重新获取：连上或断开之后，出口都变了。
void main() {
  group('出口 IP 的遮蔽', () {
    test('显示时写旗帜和地址', () {
      expect(exitIpText(flag: '🇹🇭', ip: '203.0.113.7', hidden: false, hiddenLabel: '已隐藏'), '🇹🇭 203.0.113.7');
    });

    test('遮蔽时只写「已隐藏」：地址的任何一段都不出现，国旗也不出现（国旗会露出出口在哪个国家）', () {
      final text = exitIpText(flag: '🇹🇭', ip: '203.0.113.7', hidden: true, hiddenLabel: '已隐藏');
      expect(text, '已隐藏');
      for (final part in ['203', '113', '7', '🇹🇭']) {
        expect(text.contains(part), isFalse);
      }
    });

    test('IPv6 也一样遮蔽', () {
      final text = exitIpText(flag: null, ip: '2001:db8::1', hidden: true, hiddenLabel: 'Hidden');
      expect(text, 'Hidden');
    });

    test('遮蔽的选择会记住：下次打开仍然是遮蔽的，不用每次截图前再点', () {
      SettingsStorage.mockInit();
      expect(SettingsStorage().hideExitIp, isFalse);
      SettingsStorage().hideExitIp = true;
      expect(SettingsStorage().hideExitIp, isTrue);
    });
  });

  group('出口 IP 胶囊里写什么', () {
    ({String text, bool dim}) chip({
      bool hidden = false,
      bool loading = false,
      bool failed = false,
      String? ip = '203.0.113.7',
      String? lastShown,
    }) => exitIpChip(
      hidden: hidden,
      loading: loading,
      failed: failed,
      flag: '🇹🇭',
      ip: ip,
      lastShown: lastShown,
      hiddenLabel: '已隐藏',
      failedLabel: '获取失败',
    );

    test('平时：旗帜和地址，不变淡', () {
      expect(chip(), (text: '🇹🇭 203.0.113.7', dim: false));
    });

    test('加载中、连接中：继续写上一次的地址并变淡。不换成「…」——胶囊一下子变窄，旁边的刷新键会从手指底下跳走', () {
      expect(chip(loading: true, lastShown: '🇹🇭 203.0.113.7'), (text: '🇹🇭 203.0.113.7', dim: true));
    });

    test('加载中，还从来没拿到过地址：写「…」', () {
      expect(chip(loading: true, ip: null), (text: '…', dim: true));
    });

    test('遮蔽：一直写「已隐藏」，加载中也不变淡', () {
      expect(chip(hidden: true, loading: true, lastShown: '🇹🇭 203.0.113.7'), (text: '已隐藏', dim: false));
    });

    test('失败：写失败', () {
      expect(chip(failed: true, lastShown: '🇹🇭 203.0.113.7'), (text: '获取失败', dim: false));
    });
  });

  test('连接成功后要重新获取出口 IP', () {
    expect(exitIpChanged(const ProxyStarting(), const ProxyStarted()), isTrue);
  });

  test('断开完成后要重新获取出口 IP', () {
    expect(exitIpChanged(const ProxyStopping(), const ProxyStopped()), isTrue);
  });

  test('还在连接中或断开中时不重新获取', () {
    expect(exitIpChanged(const ProxyStopped(), const ProxyStarting()), isFalse);
    expect(exitIpChanged(const ProxyStarted(), const ProxyStopping()), isFalse);
  });

  test('状态没变（例如只是延迟或模式更新）时不重新获取', () {
    expect(exitIpChanged(const ProxyStarted(), const ProxyStarted()), isFalse);
    expect(exitIpChanged(const ProxyStopped(), const ProxyStopped()), isFalse);
  });

  group('连接中换了节点', () {
    test('当前节点换了（手动换、自动选择组换了）：出口变了，重新获取', () {
      expect(exitNodeChanged('node-a', 'node-b'), isTrue);
    });

    test('节点没换（只是延迟数字更新）：不重新获取', () {
      expect(exitNodeChanged('node-a', 'node-a'), isFalse);
    });

    test('一边没有节点（刚连上、断开、切成直连）：不在这里取，连上和断开另有一次', () {
      expect(exitNodeChanged(null, 'node-a'), isFalse);
      expect(exitNodeChanged('node-a', null), isFalse);
      expect(exitNodeChanged(null, null), isFalse);
    });
  });
}

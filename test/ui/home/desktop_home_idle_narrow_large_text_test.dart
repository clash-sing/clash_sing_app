import 'dart:io';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台、没连接：窗口缩到最窄（内容宽 448）、系统字号调大、出口是很长的 IPv6 地址，
/// 最下面写着「上次更新失败」时，「重试」和出口都在窗口里，不溢出。用真的字体量宽度。
void main() {
  setUpAll(() async {
    for (final (family, file, weights) in [
      ('RobotoFlex', 'RobotoFlex', [400, 500, 600, 700, 800]),
      // 主题按跑测试的机器定汉字用哪个字体（macOS 是 PingFang SC）：两个名字都注册成随包的那一份
      ('CsSansSC', 'CsSansSC', [400, 700]),
      ('PingFang SC', 'CsSansSC', [400, 700]),
    ]) {
      final loader = FontLoader(family);
      for (final weight in weights) {
        loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$file-$weight.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
  });
  setUp(SettingsStorage.mockInit);

  for (final width in [448.0, 494.0]) {
    for (final scale in [1.0, 1.25, 1.5, 2.0]) {
      for (final language in ['zh', 'en']) {
        for (final expired in [false, true]) {
          testWidgets('内容宽 $width、$scale 倍字号、$language${expired ? '、已到期' : ''}', (tester) async {
            debugDefaultTargetPlatformOverride = TargetPlatform.windows;
            try {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = Size(width, 700);
              addTearDown(tester.view.reset);
              final rig = DesktopHomeRig(
                entry: SubscriptionItemEntry(
                  profile: ProfileEntry(
                    id: 1,
                    userOrder: 0,
                    name: '示例订阅的一条很长很长很长很长的名字',
                    url: 'https://example.com/sub',
                    expireAt: expired ? DateTime(2026).millisecondsSinceEpoch ~/ 1000 : null,
                  ),
                  singBox: homeFixture(),
                  syncStatus: SyncStatus.error,
                  failure: SyncFailure.timeout,
                ),
                ipLoader: () async =>
                    IpModel(ip: '2001:db8:85a3:8d3:1319:8a2e:370:7348', version: IpVersion.ipv6, countryCode: 'TH'),
              );
              addTearDown(rig.dispose);
              rig.vpn.push(const VpnState());
              await tester.pump();
              await tester.pumpWidget(rig.page(locale: Locale(language), textScale: scale * kDesktopTextScale));
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull);
              final page = Offset.zero & Size(width, 700);
              for (final key in ['home-sub-retry', 'exit-ip-chip', 'exit-ip-refresh-body']) {
                final rect = tester.getRect(find.byKey(ValueKey(key)));
                expect(page.contains(rect.topLeft) && page.contains(rect.bottomRight), isTrue, reason: '$key $rect');
              }
            } finally {
              debugDefaultTargetPlatformOverride = null;
            }
          });
        }
      }
    }
  }
}

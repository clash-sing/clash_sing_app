import 'dart:io';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页、已连接：最上面那一行写什么都一样高，切到「直连」、换节点时下面的内容不动。
///
/// 一行里混着两种字体（拉丁字母和汉字）时，行高会比只有一种字体的多出一两个像素。这个文件装上
/// Windows 上真实的两种字体。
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
        final bytes = File('assets/fonts/$file-$weight.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }
  });
  setUp(SettingsStorage.mockInit);

  for (final scale in [1.0, 1.1, 1.3]) {
    testWidgets('直连、只有拉丁字母的节点、混着汉字的节点：开关那一排在同一个高度（$scale 倍字号）', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(856, 640);
        addTearDown(tester.view.reset);
        Future<double> top({String node = 'node-a', String mode = 'Rule'}) async {
          final rig = DesktopHomeRig(nodes: [node, 'node-b']);
          addTearDown(rig.dispose);
          rig.vpn.push(
            VpnState(
              proxyState: const ProxyStarted(),
              clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: mode),
            ),
          );
          await tester.pump();
          await tester.pumpWidget(rig.page(textScale: scale));
          await tester.pumpAndSettle();
          final at = tester.getRect(find.byKey(const ValueKey('home-mode'))).top;
          await tester.pumpWidget(const SizedBox());
          return at;
        }

        final latin = await top();
        expect(await top(node: '🇯🇵 示例 node 01'), latin, reason: '带国旗');
        expect(await top(mode: 'Direct'), latin, reason: '直连');
        expect(await top(node: '示例 node 01'), latin, reason: '混着汉字');
        expect(await top(node: '示例节点'), latin, reason: '只有汉字');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

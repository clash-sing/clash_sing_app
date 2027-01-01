import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页，连接失败时原因上面那一句「怎么办」：在实际的宽度和字号下折行要自然，
/// 不能第二行只剩几个字（还会把一个词拆到两行）。
///
/// 测试字体里每个字都是一个字号见方，汉字在真实字体里也是这么宽，所以中文量得准；英文的字宽
/// 差得远，这个文件装上真实的 Roboto Flex 再量（单独一个文件，不影响别的测试）。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });
  setUp(SettingsStorage.mockInit);
  tearDown(() => DesktopLog.failureReason.value = null);

  const portRaw = 'start inbound: start inbound/mixed[mixed]: listen tcp 127.0.0.1:7890: bind: address already in use';
  const configRaw = 'decode config: outbounds[4].transport: unknown transport type: xhttp';
  const kernelRaw =
      'start failed: sing-box exited: exit status 1; recent output: FATAL[0000] start service: Access is denied.';
  const ruleSetRaw = 'initial rule-set: geosite-cn: Get "https://example.com/geosite-cn.srs": dial tcp: i/o timeout';

  final cases = <(String, TargetPlatform, VpnErrorKind, String, String Function(S))>[
    ('配置读不了', TargetPlatform.windows, VpnErrorKind.other, configRaw, (s) => s.connectFailBadConfig),
    ('端口被占用', TargetPlatform.windows, VpnErrorKind.other, portRaw, (s) => s.connectFailPortInUseAt('7890')),
    ('启动内核时出错', TargetPlatform.windows, VpnErrorKind.other, kernelRaw, (s) => s.connectFailKernel),
    ('规则集下载失败', TargetPlatform.windows, VpnErrorKind.ruleSetDownload, ruleSetRaw, (s) => s.connectFailRuleSetHint),
  ];
  const locales = [Locale('zh'), Locale('en'), Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')];

  for (final (name, platform, kind, raw, hintOf) in cases) {
    for (final locale in locales) {
      testWidgets('$name，$locale：「怎么办」那一句一行写得下（留出余量），或者第二行不止几个字', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(856, 640);
          addTearDown(tester.view.reset);
          final rig = DesktopHomeRig();
          addTearDown(rig.dispose);
          rig.vpn.push(VpnState(failure: kind));
          DesktopLog.failureReason.value = raw;
          await tester.pump();
          await tester.pumpWidget(rig.page(locale: locale));
          await tester.pumpAndSettle();

          final hint = hintOf(lookupS(locale));
          final paragraph = tester
              .renderObjectList<RenderParagraph>(
                find.descendant(of: find.byKey(const ValueKey('home-idle-reason')), matching: find.byType(RichText)),
              )
              .singleWhere((p) => p.text.toPlainText() == hint);
          // 按这一段实际拿到的宽度、字号、字体重排一遍，取每一行的宽
          final painter = TextPainter(
            text: paragraph.text,
            textDirection: TextDirection.ltr,
            textScaler: paragraph.textScaler,
          )..layout(maxWidth: paragraph.constraints.maxWidth);
          final lines = painter.computeLineMetrics().map((m) => m.width).toList();
          painter.dispose();
          final width = paragraph.constraints.maxWidth;
          // 一个汉字占的宽：字号加字距
          final style = paragraph.text.style!;
          final glyph = paragraph.textScaler.scale(style.fontSize!) + (style.letterSpacing ?? 0);

          if (lines.length == 1) {
            // 一行写得下的，离折行至少差 2 个字：系统字体的字宽和这里量的略有出入，也不会折出一两个字
            expect(lines.single, lessThanOrEqualTo(width - 2 * glyph), reason: hint);
          } else {
            expect(lines.last, greaterThanOrEqualTo(width / 4), reason: '$hint\n各行宽：$lines');
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }
}

import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'home/desktop_home_rig.dart';
import 'subs/subs_page_tv_harness.dart';

/// 「选中的节点配置有错，换一个节点后再更新」：下一步写在后半句，窄屏、英文、大字号下都要写全。
void main() {
  setUpAll(() async {
    for (final family in ['RobotoFlex', 'Roboto']) {
      final loader = FontLoader(family);
      for (final weight in [400, 500, 600, 700, 800]) {
        loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
  });
  setUp(SettingsStorage.mockInit);

  const locales = [Locale('zh'), Locale('en')];
  const failure = SyncFailure.selectedNodeRejected;
  SubscriptionItemEntry entry({bool usage = false, List<String> nodes = const []}) => SubscriptionItemEntry(
    profile: ProfileEntry(
      id: 1,
      userOrder: 0,
      name: '示例订阅的名字比较长',
      url: 'https://example.com/sub',
      totalBytes: usage ? 100 << 30 : null,
      uploadBytes: usage ? 0 : null,
      downloadBytes: usage ? 10 << 30 : null,
    ),
    singBox: homeFixture(),
    syncStatus: SyncStatus.error,
    failure: failure,
    failureNodes: nodes,
  );

  void expectWhole(WidgetTester tester, Locale locale, {String? text}) {
    expect(tester.takeException(), isNull);
    final words = find.textContaining(text ?? lookupS(locale).syncFailureSelectedNodeRejected);
    expect(words, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: words, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse, reason: '没有写全');
  }

  void screen(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  for (final locale in locales) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('手机主页（$locale，字号 $scale 倍）', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          screen(tester, const Size(360, 780));
          final rig = DesktopHomeRig(entry: entry(usage: true));
          addTearDown(rig.dispose);
          rig.vpn.push(connectedState());
          await tester.pumpWidget(rig.page(phone: true, locale: locale, textScale: scale));
          await tester.pumpAndSettle();
          final l10n = lookupS(locale);
          expectWhole(tester, locale, text: l10n.syncFailedBecause(l10n.syncFailureSelectedNodeRejected));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }

    for (final width in [494.0, 640.0, 1000.0]) {
      for (final (name, state) in [('没连接', const VpnState()), ('已连接', connectedState())]) {
        testWidgets('电脑主页（$locale，宽 $width，$name）', (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.windows;
          try {
            screen(tester, Size(width, 700));
            final rig = DesktopHomeRig(entry: entry());
            addTearDown(rig.dispose);
            rig.vpn.push(state);
            await tester.pumpWidget(rig.page(locale: locale));
            await tester.pumpAndSettle();
            expectWhole(tester, locale);
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }

    testWidgets('订阅条目的失败行，340 宽、字号 1.3 倍（$locale）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 240,
                  child: SubscriptionFailureLine(profileId: 1, entry: entry(nodes: ['🎬 流媒体']), ink: const Color(0xFF000000)),
                ),
              ),
            ),
          ),
        ),
      );
      expectWhole(tester, locale, text: lookupS(locale).syncFailureSelectedNodeRejectedIn('🎬 流媒体'));
    });

    testWidgets('电视的订阅页（$locale）', (tester) async {
      final page = await pumpSubsTv(tester, ids: [1], currentId: 1, locale: locale);
      page.items.put(entry(usage: true, nodes: ['🎬 流媒体']));
      await settleFrames(tester);
      final l10n = lookupS(locale);
      expectWhole(tester, locale, text: l10n.syncFailedBecause(l10n.syncFailureSelectedNodeRejectedIn('🎬 流媒体')));
    });
  }
}

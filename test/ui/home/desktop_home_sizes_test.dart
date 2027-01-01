import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 默认窗口（内容面 624 宽、桌面的默认字号）下，主页各处落在尺寸表的位置上。
void main() {
  setUp(SettingsStorage.mockInit);

  const width = 624.0;

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() body, {
    double w = width,
    Locale locale = const Locale('zh'),
    bool connected = true,
    double height = 668,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(w, height);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    rig.vpn.push(connected ? connectedState() : const VpnState());
    try {
      await tester.pumpWidget(rig.page(textScale: kDesktopTextScale, locale: locale));
      await tester.pumpAndSettle();
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('「断开」36 高，右边到 14', (tester) async {
    await open(tester, () async {
      final body = tester.getRect(
        find.descendant(of: find.byKey(const ValueKey('home-disconnect')), matching: find.byType(Container)).first,
      );
      expect(body.height, 36);
      expect(body.right, width - DesktopLook.blockEdge);
    });
  });

  testWidgets('出站模式 32 高，从 14 起；字和别的切换一样大，左右各空 14', (tester) async {
    await open(tester, () async {
      final grid = tester.getRect(find.byKey(const ValueKey('mode-tiles')));
      expect((grid.left, grid.height), (DesktopLook.blockEdge, 32));
      final first = tester.getRect(find.text('规则'));
      expect(first.left - grid.left, closeTo(14, 1));
      expect(tester.renderObject<RenderParagraph>(find.text('规则')).text.style!.fontSize, 13);
    });
  });

  testWidgets('出口：读数 28 高，刷新的圆右边到 14', (tester) async {
    await open(tester, () async {
      final chip = find.byWidgetPredicate((w) => w is Capsule && w.size == CapsuleSize.readout);
      expect(tester.getSize(find.descendant(of: chip, matching: find.byType(Container)).first).height, 28);
      final refresh = tester.getRect(find.byKey(const ValueKey('exit-ip-refresh-body')));
      expect((refresh.height, refresh.right), (28, width - DesktopLook.blockEdge));
    });
  });

  testWidgets('英文界面：写在同一排的模式说明放不下时折到第二行，不截断', (tester) async {
    await open(tester, locale: const Locale('en'), w: 1200, () async {
      final hint = find.byKey(const ValueKey('home-mode-hint'));
      expect(tester.renderObject<RenderParagraph>(hint).didExceedMaxLines, isFalse);
      expect(tester.getRect(hint).top, lessThan(tester.getRect(find.byKey(const ValueKey('mode-tiles'))).bottom), reason: '在同一排');
    });
  });

  testWidgets('100% 缩放：出站模式、出口、分隔线、节点列表都从整像素开始，不糊', (tester) async {
    await open(tester, () async {
      for (final key in ['mode-tiles', 'exit-ip-refresh-body', 'home-nodes']) {
        final r = tester.getRect(find.byKey(ValueKey(key)));
        expect((r.top % 1, r.height % 1), (0, 0), reason: key);
      }
    });
  });

  testWidgets('100% 缩放：没连接时「连接」按钮从整像素开始，窗口高度是单是双都一样', (tester) async {
    for (final height in [668.0, 669.0]) {
      await open(tester, connected: false, height: height, () async {
        final r = tester.getRect(find.byKey(const ValueKey('home-idle-connect')));
        expect((r.top % 1, r.height % 1), (0, 0), reason: '$height');
      });
    }
  });
}

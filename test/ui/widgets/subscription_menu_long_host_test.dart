import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 鼠标操作的平台：菜单里带主机名的那一项，主机名很长时在菜单宽度之内省略，不撑破菜单。
void main() {
  const host = 'a-very-long-subscription-panel-host-name.example.com';

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testWidgets('主机名很长的「打开订阅主页」（$locale）：菜单不溢出，文字在菜单之内，读屏读到完整的一句', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpSubscriptionRow(tester, webPageUrl: 'https://$host/user', locale: locale);
        final l10n = S.of(tester.element(find.byType(SubscriptionItem)));
        final gesture = await tester.startGesture(
          tester.getCenter(find.text(kRowName).first),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.up();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: '菜单项的文字超出了菜单的宽度');
        final label = find.textContaining(host);
        expect(label, findsOneWidget);
        final item = tester.getRect(find.ancestor(of: label, matching: find.byType(PopupMenuItem<int>)));
        final text = tester.getRect(label);
        expect(text.right, lessThanOrEqualTo(item.right), reason: '文字伸到了菜单项的外面');
        expect(tester.getSize(label).height, lessThan(30), reason: '文字折成了两行');
        // 画面上省略了，读屏仍读完整的一句
        expect(find.bySemanticsLabel('${l10n.a11yOpenSubscriptionSite}（$host）'), findsOneWidget);
        // 短的几项不受影响
        expect(find.text(l10n.syncSubscription), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

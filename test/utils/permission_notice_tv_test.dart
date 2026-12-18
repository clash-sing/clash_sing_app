import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

import '../helpers/tv_mode_helper.dart';

/// 按下连接后可能接连出现两条权限说明和一句「正在更新订阅…」。电视上的权限说明没有按钮，
/// 只能靠读：两条先后显示，不被进度顶掉。别的提示照旧马上替换。
void main() {
  late PermissionHandlerPlatform original;

  setUp(() {
    original = PermissionHandlerPlatform.instance;
    PermissionHandlerPlatform.instance = _DeniedForever();
  });
  tearDown(() {
    PermissionHandlerPlatform.instance = original;
    resetTvMode();
  });

  Future<BuildContext> pumpContext(WidgetTester tester, {required bool tv, Size size = const Size(1280, 720)}) async {
    await setTvMode(tv);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: tv ? tvTheme(Brightness.light, connected: false) : lightTheme,
        scaffoldMessengerKey: scaffoldMessengerKey,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) {
            captured = context;
            return const Scaffold();
          },
        ),
      ),
    );
    return captured;
  }

  Future<void> wait(WidgetTester tester, int milliseconds) async {
    for (var left = milliseconds; left > 0; left -= 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('电视：两条权限说明先后显示，每条最多 12 秒', (tester) async {
    final context = await pumpContext(tester, tv: true);
    final first = find.text(S.of(context).tvNotificationOffTip);
    final second = find.text(S.of(context).tvLocalNetworkTip);

    await requestNotificationPermission(context);
    await requestLocalNetworkPermission(context);
    await wait(tester, 4000);
    expect(first, findsOneWidget);
    expect(second, findsNothing);
    await wait(tester, 8300);
    expect(first, findsNothing);
    expect(second, findsOneWidget, reason: '第一条收起以后第二条没有接上');
    await wait(tester, 12500);
    expect(first, findsNothing);
    expect(second, findsNothing);
  });

  testWidgets('电视：权限说明显示着时不弹「正在更新订阅…」；都收起以后照常弹', (tester) async {
    final context = await pumpContext(tester, tv: true);
    final l10n = S.of(context);
    await requestNotificationPermission(context);
    await requestLocalNetworkPermission(context);
    await wait(tester, 300);

    var gate = Completer<bool>();
    var done = ensureSubscriptionFresh(updater: _SlowUpdater(gate), selectedProfile: _profile);
    await wait(tester, 300);
    expect(find.text(l10n.subscriptionUpdating), findsNothing);
    expect(find.text(l10n.tvNotificationOffTip), findsOneWidget);
    gate.complete(true);
    await done;
    await wait(tester, 300);
    expect(find.text(l10n.tvNotificationOffTip), findsOneWidget, reason: '更新结束时不该收起权限说明');

    await wait(tester, 12500);
    expect(find.text(l10n.tvLocalNetworkTip), findsOneWidget);
    gate = Completer<bool>();
    done = ensureSubscriptionFresh(updater: _SlowUpdater(gate), selectedProfile: _profile);
    await wait(tester, 300);
    expect(find.text(l10n.subscriptionUpdating), findsNothing);
    gate.complete(true);
    await done;

    await wait(tester, 12500);
    gate = Completer<bool>();
    done = ensureSubscriptionFresh(updater: _SlowUpdater(gate), selectedProfile: _profile);
    await wait(tester, 300);
    expect(find.text(l10n.subscriptionUpdating), findsOneWidget);
    gate.complete(true);
    await done;
    await tester.pumpAndSettle();
  });

  testWidgets('电视：别的提示马上替换权限说明，排着的那条也不再出来', (tester) async {
    final context = await pumpContext(tester, tv: true);
    final l10n = S.of(context);
    await requestNotificationPermission(context);
    await requestLocalNetworkPermission(context);
    await wait(tester, 300);

    SnackBarUtil.showError('示例：出错');
    await wait(tester, 300);
    expect(find.text('示例：出错'), findsOneWidget);
    expect(find.text(l10n.tvNotificationOffTip), findsNothing);
    SnackBarUtil.show('示例：后一条');
    await wait(tester, 300);
    expect(find.text('示例：后一条'), findsOneWidget);
    expect(find.text('示例：出错'), findsNothing);
    await wait(tester, 13000);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(l10n.tvLocalNetworkTip), findsNothing);

    // 被替换过以后，再来的权限说明照常显示；它也马上替换别的提示
    SnackBarUtil.show('示例：又一条');
    await wait(tester, 300);
    await requestLocalNetworkPermission(context);
    await wait(tester, 300);
    expect(find.text(l10n.tvLocalNetworkTip), findsOneWidget);
    expect(find.text('示例：又一条'), findsNothing);
    await wait(tester, 13000);
  });

  testWidgets('电视：排着不止一条时依次显示，一条不少', (tester) async {
    await pumpContext(tester, tv: true);
    for (final text in ['说明一', '说明二', '说明三']) {
      SnackBarUtil.showPermissionNotice(text);
    }
    for (final text in ['说明一', '说明二', '说明三']) {
      await wait(tester, 1000);
      expect(find.text(text), findsOneWidget);
      // 很短的一句留 5 秒
      await wait(tester, 4200);
    }
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('电视：说明还没收起就又按了一次连接，同一条不重复排', (tester) async {
    final context = await pumpContext(tester, tv: true);
    for (var i = 0; i < 3; i++) {
      await requestNotificationPermission(context);
      await requestLocalNetworkPermission(context);
      await wait(tester, 300);
    }
    await wait(tester, 25000);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (name, size) in const [('手机', Size(400, 800)), ('平板', Size(1280, 800))]) {
    testWidgets('$name：后一条权限说明马上替换前一条，有按钮时不弹「正在更新订阅…」', (tester) async {
      final context = await pumpContext(tester, tv: false, size: size);
      final l10n = S.of(context);
      await requestNotificationPermission(context);
      await wait(tester, 300);
      expect(find.text(l10n.permanentlyDeniedNotificationPermissionTip), findsOneWidget);
      await requestLocalNetworkPermission(context);
      await wait(tester, 300);
      expect(find.text(l10n.permanentlyDeniedNotificationPermissionTip), findsNothing);
      expect(find.text(l10n.permanentlyDeniedLocalNetworkPermissionTip), findsOneWidget);

      final gate = Completer<bool>();
      final done = ensureSubscriptionFresh(updater: _SlowUpdater(gate), selectedProfile: _profile);
      await wait(tester, 300);
      expect(find.text(l10n.subscriptionUpdating), findsNothing);
      gate.complete(true);
      await done;
      await wait(tester, 13000);
      expect(find.byType(SnackBar), findsNothing);
    });
  }
}

ProfileEntry _profile() => ProfileEntry(id: 1, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub');

class _SlowUpdater extends SubscriptionAutoUpdater {
  _SlowUpdater(this.gate) : super(profiles: () => const [], syncProfile: (id, {silent = true}) async => true);

  final Completer<bool> gate;

  @override
  bool isDue(ProfileEntry p) => true;

  @override
  Future<bool> updateNow(int profileId) => gate.future;
}

class _DeniedForever extends PermissionHandlerPlatform {
  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async => PermissionStatus.permanentlyDenied;

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(List<Permission> permissions) async => {
    for (final permission in permissions) permission: PermissionStatus.permanentlyDenied,
  };
}

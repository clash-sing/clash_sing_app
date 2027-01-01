import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

import '../helpers/tv_mode_helper.dart';

/// 通知权限被拒时的提示。系统的权限对话框在 host 上弹不出来，用假平台接口代替。
void main() {
  late PermissionHandlerPlatform original;

  setUp(() => original = PermissionHandlerPlatform.instance);
  tearDown(() => PermissionHandlerPlatform.instance = original);

  Future<BuildContext> pumpContext(WidgetTester tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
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

  testWidgets('手机上：申请后被拒，提示带「确定」（再问一次）', (tester) async {
    final fake = _FakePermissionHandler(status: PermissionStatus.denied, requestResult: PermissionStatus.denied);
    PermissionHandlerPlatform.instance = fake;
    final context = await pumpContext(tester);

    expect(await requestNotificationPermission(context), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(S.of(context).deniedNotificationPermissionTip), findsOneWidget);
    expect(find.text(S.of(context).ok), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 13));
  });

  testWidgets('手机上：已被永久拒绝，提示去手机的设置里打开，按钮写「去设置」，点了打开系统设置', (tester) async {
    final fake = _FakePermissionHandler(status: PermissionStatus.permanentlyDenied);
    PermissionHandlerPlatform.instance = fake;
    final context = await pumpContext(tester);

    expect(await requestNotificationPermission(context), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(S.of(context).permanentlyDeniedNotificationPermissionTip), findsOneWidget);
    expect(find.text(S.of(context).ok), findsNothing);
    await tester.tap(find.text(S.of(context).goToSettings));
    expect(fake.settingsOpened, 1);
    await tester.pumpAndSettle(const Duration(seconds: 13));
  });

  testWidgets('手机上：这一次选了不再询问，按钮同样写「去设置」', (tester) async {
    PermissionHandlerPlatform.instance = _FakePermissionHandler(
      status: PermissionStatus.denied,
      requestResult: PermissionStatus.permanentlyDenied,
    );
    final context = await pumpContext(tester);

    expect(await requestNotificationPermission(context), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(S.of(context).goToSettings), findsOneWidget);
    expect(find.text(S.of(context).ok), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 13));
  });

  // 电视上提示条不带按钮（要抢焦点才按得到）；「前往手机的设置」换成电视上的说法
  group('电视上', () {
    setUp(() => setTvMode(true));
    tearDown(resetTvMode);

    testWidgets('申请后被拒：写看不到状态通知、下次连接再问，不带按钮', (tester) async {
      PermissionHandlerPlatform.instance =
          _FakePermissionHandler(status: PermissionStatus.denied, requestResult: PermissionStatus.denied);
      final context = await pumpContext(tester);

      expect(await requestNotificationPermission(context), isFalse);
      await tester.pumpAndSettle();
      expect(find.text(S.of(context).tvNotificationDeniedTip), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 13));
    });

    for (final (status, requestResult) in const [
      (PermissionStatus.permanentlyDenied, null),
      (PermissionStatus.denied, PermissionStatus.permanentlyDenied),
      (PermissionStatus.denied, PermissionStatus.restricted),
    ]) {
      testWidgets('通知权限关着（$status → ${requestResult ?? '不再申请'}）：写在电视的系统设置里打开，不带按钮', (tester) async {
        PermissionHandlerPlatform.instance = _FakePermissionHandler(status: status, requestResult: requestResult);
        final context = await pumpContext(tester);

        expect(await requestNotificationPermission(context), isFalse);
        await tester.pumpAndSettle();
        expect(find.text(S.of(context).tvNotificationOffTip), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
        await tester.pumpAndSettle(const Duration(seconds: 13));
      });
    }
  });
}

class _FakePermissionHandler extends PermissionHandlerPlatform {
  _FakePermissionHandler({required this.status, this.requestResult});

  final PermissionStatus status;
  final PermissionStatus? requestResult;

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async => status;

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(List<Permission> permissions) async => {
    for (final permission in permissions) permission: requestResult ?? status,
  };

  int settingsOpened = 0;

  @override
  Future<bool> openAppSettings() async {
    settingsOpened++;
    return true;
  }
}

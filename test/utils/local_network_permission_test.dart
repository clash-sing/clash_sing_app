import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

import '../helpers/tv_mode_helper.dart';

/// 本地网络权限的判定与申请流程。
///
/// 真实的系统权限对话框无法在 host 上弹出：申请流程用假平台接口验证，
/// 「什么时候该申请」用纯函数验证。
void main() {
  test('仅 Android 17（API 37）及以上需要申请', () {
    expect(
      shouldRequestLocalNetworkPermission(isAndroid: true, sdkInt: 37),
      isTrue,
    );
    expect(
      shouldRequestLocalNetworkPermission(isAndroid: true, sdkInt: 38),
      isTrue,
    );
    // Android 16 及以下没有本地网络保护，不申请
    expect(
      shouldRequestLocalNetworkPermission(isAndroid: true, sdkInt: 36),
      isFalse,
    );
    // 非 Android 平台不申请
    expect(
      shouldRequestLocalNetworkPermission(isAndroid: false, sdkInt: 37),
      isFalse,
    );
    // 取不到系统版本时按不需要处理，避免申请系统不认识的权限
    expect(
      shouldRequestLocalNetworkPermission(isAndroid: true, sdkInt: null),
      isFalse,
    );
  });

  group('requestLocalNetworkPermission', () {
    late PermissionHandlerPlatform original;

    setUp(() {
      original = PermissionHandlerPlatform.instance;
    });

    tearDown(() {
      PermissionHandlerPlatform.instance = original;
    });

    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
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

    testWidgets('已授予：不再申请，直接返回 true', (tester) async {
      final fake = _FakePermissionHandler(status: PermissionStatus.granted);
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context), isTrue);
      expect(fake.requestCount, 0, reason: '已授予时不该再弹框');
      expect(find.text(S.of(context).deniedLocalNetworkPermissionTip), findsNothing);
    });

    testWidgets('申请后授予：返回 true，不提示', (tester) async {
      final fake = _FakePermissionHandler(
        status: PermissionStatus.denied,
        requestResult: PermissionStatus.granted,
      );
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context), isTrue);
      expect(fake.requestCount, 1);
      await tester.pump();
      expect(find.text(S.of(context).deniedLocalNetworkPermissionTip), findsNothing);
    });

    testWidgets('申请后被拒：返回 false，提示局域网设备会超时', (tester) async {
      final fake = _FakePermissionHandler(
        status: PermissionStatus.denied,
        requestResult: PermissionStatus.denied,
      );
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context), isFalse);
      expect(fake.requestCount, 1);
      await tester.pumpAndSettle();
      expect(find.text(S.of(context).deniedLocalNetworkPermissionTip), findsOneWidget);
      expect(find.text(S.of(context).goToSettings), findsOneWidget);
    });

    testWidgets('已被永久拒绝：不再申请，提示去设置', (tester) async {
      final fake = _FakePermissionHandler(
        status: PermissionStatus.permanentlyDenied,
      );
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context), isFalse);
      expect(fake.requestCount, 0, reason: '永久拒绝后系统不会再弹框');
      await tester.pumpAndSettle();
      expect(
        find.text(S.of(context).permanentlyDeniedLocalNetworkPermissionTip),
        findsOneWidget,
      );
      expect(find.text(S.of(context).goToSettings), findsOneWidget);
    });

    testWidgets('申请后永久拒绝：返回 false，提示去设置', (tester) async {
      final fake = _FakePermissionHandler(
        status: PermissionStatus.denied,
        requestResult: PermissionStatus.permanentlyDenied,
      );
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context), isFalse);
      expect(fake.requestCount, 1);
      await tester.pumpAndSettle();
      expect(
        find.text(S.of(context).permanentlyDeniedLocalNetworkPermissionTip),
        findsOneWidget,
      );
    });

    testWidgets('Web 导入申请后被拒：提示手机可能打不开导入页，不说局域网设备', (tester) async {
      final fake = _FakePermissionHandler(
        status: PermissionStatus.denied,
        requestResult: PermissionStatus.denied,
      );
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context, forWebImport: true), isFalse);
      await tester.pumpAndSettle();
      expect(find.text(S.of(context).webImportDeniedLocalNetworkTip), findsOneWidget);
      expect(find.text(S.of(context).deniedLocalNetworkPermissionTip), findsNothing);
      expect(find.text(S.of(context).goToSettings), findsOneWidget);
    });

    testWidgets('Web 导入时已被永久拒绝：提示手机可能打不开导入页并引导去设置', (tester) async {
      final fake = _FakePermissionHandler(status: PermissionStatus.permanentlyDenied);
      PermissionHandlerPlatform.instance = fake;
      final context = await pumpContext(tester);

      expect(await requestLocalNetworkPermission(context, forWebImport: true), isFalse);
      await tester.pumpAndSettle();
      expect(
        find.text(S.of(context).webImportPermanentlyDeniedLocalNetworkTip),
        findsOneWidget,
      );
      expect(
        find.text(S.of(context).permanentlyDeniedLocalNetworkPermissionTip),
        findsNothing,
      );
    });

    // 导入页的权限说明一直留着的话，离开导入页以后还挡在别的页面上
    for (final (name, status, request) in [
      ('申请后被拒', PermissionStatus.denied, PermissionStatus.denied),
      ('已被永久拒绝', PermissionStatus.permanentlyDenied, null),
    ]) {
      testWidgets('电视上 Web 导入$name：权限说明到时间自己收起；这时来了新的提示条，新的马上显示', (tester) async {
        addTearDown(resetTvMode);
        await setTvMode(true);
        PermissionHandlerPlatform.instance = _FakePermissionHandler(status: status, requestResult: request);
        final context = await pumpContext(tester);
        final l10n = S.of(context);
        final tip = l10n.tvWebImportLocalNetworkTip;

        expect(await requestLocalNetworkPermission(context, forWebImport: true), isFalse);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(tip), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
        await tester.pump(const Duration(seconds: 13));
        await tester.pumpAndSettle();
        expect(find.text(tip), findsNothing, reason: '电视上的权限说明一直留着');

        await requestLocalNetworkPermission(context, forWebImport: true);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(tip), findsOneWidget);
        SnackBarUtil.show('示例：之后的提示', context: context);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('示例：之后的提示'), findsOneWidget);
        expect(find.text(tip), findsNothing, reason: '新的提示条排在权限说明后面');
        await tester.pumpAndSettle(const Duration(seconds: 13));
      });
    }

    // 电视上提示条不带按钮（要抢焦点才按得到），只写去哪里打开
    group('电视上', () {
      setUp(() => setTvMode(true));
      tearDown(resetTvMode);

      for (final (status, requestResult) in const [
        (PermissionStatus.denied, PermissionStatus.denied),
        (PermissionStatus.permanentlyDenied, null),
        (PermissionStatus.denied, PermissionStatus.permanentlyDenied),
      ]) {
        testWidgets('被拒（$status → ${requestResult ?? '不再申请'}）：写电视上去哪里打开，不带「去设置」按钮', (tester) async {
          PermissionHandlerPlatform.instance = _FakePermissionHandler(status: status, requestResult: requestResult);
          final context = await pumpContext(tester);

          expect(await requestLocalNetworkPermission(context), isFalse);
          await tester.pumpAndSettle();
          expect(find.text(S.of(context).tvLocalNetworkTip), findsOneWidget);
          expect(find.text(S.of(context).goToSettings), findsNothing);
          expect(find.byType(TextButton), findsNothing);
          await tester.pumpAndSettle(const Duration(seconds: 13));
        });
      }
    });
  });
}

/// 假权限平台：记录申请次数与跳转设置的次数。
class _FakePermissionHandler extends PermissionHandlerPlatform {
  _FakePermissionHandler({required this.status, this.requestResult});

  /// 首次查询的状态。
  final PermissionStatus status;

  /// 调用申请后返回的状态；不传时沿用 [status]。
  final PermissionStatus? requestResult;

  int requestCount = 0;
  int openSettingsCount = 0;

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async {
    return status;
  }

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(
    List<Permission> permissions,
  ) async {
    requestCount++;
    return {
      for (final permission in permissions)
        permission: requestResult ?? status,
    };
  }

  @override
  Future<bool> openAppSettings() async {
    openSettingsCount++;
    return true;
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/subscription/mobile/scan_layer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

/// 扫码层：相机打不开时写中文的原因，没有权限时给一颗「去设置」。
void main() {
  late MobileScannerPlatform scanner;
  late PermissionHandlerPlatform permission;

  setUp(() {
    // 相机的开关在插件里排队，锁是全局的：不清掉时，这一条的相机一直等上一条关完
    MobileScannerController.resetPlatformSessionOwner();
    scanner = MobileScannerPlatform.instance;
    permission = PermissionHandlerPlatform.instance;
  });
  tearDown(() {
    MobileScannerPlatform.instance = scanner;
    PermissionHandlerPlatform.instance = permission;
  });

  late int closed;
  Future<void> pump(WidgetTester tester, {MobileScannerErrorCode? error, double textScale = 1, Size? size}) async {
    closed = 0;
    MobileScannerPlatform.instance = _FakeScanner(error);
    if (size != null) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: ScanLayer(onDetect: (_) {}, onClose: () => closed++),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('相机开着：写「对准订阅的二维码」', (tester) async {
    await pump(tester);
    expect(find.text('对准订阅的二维码'), findsOneWidget);
  });

  testWidgets('没有相机权限：写中文原因，「去设置」打开系统设置并关掉扫码层', (tester) async {
    final settings = _FakePermission();
    PermissionHandlerPlatform.instance = settings;
    await pump(tester, error: MobileScannerErrorCode.permissionDenied);
    expect(find.text('没有相机权限，扫不了二维码'), findsOneWidget);
    expect(find.textContaining('denied'), findsNothing);
    // 没有画面可以对准
    expect(find.text('对准订阅的二维码'), findsNothing);
    await tester.tap(find.text('去设置'));
    await tester.pumpAndSettle();
    expect(settings.opened, 1);
    // 从设置回来时相机不会自己重开：回到表单，再点一次「扫描二维码」
    expect(closed, 1);
  });

  testWidgets('相机因为别的原因打不开：写可以改用粘贴，不放「去设置」', (tester) async {
    await pump(tester, error: MobileScannerErrorCode.genericError);
    expect(find.text('打不开相机，可以改用粘贴'), findsOneWidget);
    expect(find.textContaining('error'), findsNothing);
    expect(find.text('去设置'), findsNothing);
    expect(find.text('对准订阅的二维码'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('close-scanner')));
    expect(closed, 1);
  });

  testWidgets('横屏、2 倍字：原因和「去设置」都在屏幕里，不和返回键叠', (tester) async {
    await pump(tester, error: MobileScannerErrorCode.permissionDenied, textScale: 2, size: const Size(640, 320));
    expect(tester.takeException(), isNull);
    final text = tester.getRect(find.text('没有相机权限，扫不了二维码'));
    final back = tester.getRect(find.byKey(const ValueKey('close-scanner')));
    expect(text.overlaps(back), isFalse);
    expect(tester.getRect(find.text('去设置')).bottom, lessThan(320));
  });
}

class _FakePermission extends PermissionHandlerPlatform {
  int opened = 0;

  @override
  Future<bool> openAppSettings() async {
    opened++;
    return true;
  }
}

class _FakeScanner extends MobileScannerPlatform {
  _FakeScanner(this.error);

  final MobileScannerErrorCode? error;

  @override
  Stream<BarcodeCapture?> get barcodesStream => const Stream.empty();
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() => const SizedBox();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    final code = error;
    if (code != null) throw MobileScannerException(errorCode: code);
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
      numberOfCameras: 1,
      initialDeviceOrientation: DeviceOrientation.portraitUp,
    );
  }
}

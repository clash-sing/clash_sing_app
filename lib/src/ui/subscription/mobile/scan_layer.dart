import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

/// 扫码层：相机画面铺满整屏，上面有看得见的出口和一句说明。
///
/// 只靠系统返回退出的话，用手势导航的人会以为卡住了。
class ScanLayer extends StatelessWidget {
  const ScanLayer({super.key, required this.onDetect, required this.onClose});

  final void Function(BarcodeCapture capture) onDetect;
  final VoidCallback onClose;

  // 相机画面可能很亮：标题和底部说明都垫一块深色底
  static const _shade = Color(0x99000000);

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    // Material 提供文字的默认样式（少了它文字下面会出现黄色下划线）
    return Material(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            tapToFocus: true,
            onDetect: onDetect,
            // 只在有画面时出现：打不开时没有东西可以对准
            overlayBuilder: (context, _) => SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: const ShapeDecoration(shape: StadiumBorder(), color: _shade),
                    child: Text(
                      l10n.scanHint,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            errorBuilder: (context, error) =>
                _CameraError(denied: error.errorCode == MobileScannerErrorCode.permissionDenied, onClose: onClose),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      RoundIconButton(
                        key: const ValueKey('close-scanner'),
                        icon: CsIcons.arrowBack,
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        color: _shade,
                        iconColor: Colors.white,
                        onTap: onClose,
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: const ShapeDecoration(shape: StadiumBorder(), color: _shade),
                        child: Text(
                          l10n.scanQRCode,
                          style: const TextStyle(
                            fontSize: AppType.s16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 相机打不开时代替画面的那一块：一句原因，没有权限时下面一颗「去设置」。
class _CameraError extends StatelessWidget {
  const _CameraError({required this.denied, required this.onClose});

  final bool denied;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          // 上面让出返回键那一行
          padding: const EdgeInsets.fromLTRB(32, 72, 32, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                denied ? l10n.cameraNotAllowed : l10n.cameraFailed,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: AppType.s16, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              if (denied) ...[
                const SizedBox(height: 12),
                Capsule(
                  size: CapsuleSize.action,
                  color: Colors.white,
                  // 从设置回来时相机不会自己重开：回到表单，再点一次「扫描二维码」
                  onTap: () {
                    openAppSettings();
                    onClose();
                  },
                  child: CapsuleLabel(l10n.goToSettings, size: CapsuleSize.action, color: Colors.black),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

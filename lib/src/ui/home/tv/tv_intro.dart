import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// 电视冷启动时主屏的开场：接住系统的启动画面（深蓝底、正中一只白猫），猫移到主屏左上角的
/// 品牌位置、换成那里的颜色，主屏同时露出来。一个进程只放一次（只在冷启动时），
/// 系统关了动画时不放。不循环、不模糊，只动一个标志的位置、大小和颜色，外加一层渐淡的底色。
abstract final class TvIntro {
  /// 系统启动画面的底色和猫的颜色（`colorBackground` 和启动图标单色层的颜色）。
  static const Color splashBackground = Color(0xFF041A48);
  static const Color splashLogo = Color(0xFFF8F8F8);

  /// 开场多长。
  static const Duration duration = Duration(milliseconds: 500);

  /// 主屏第一帧出来以后等多久才开始动：系统把应用窗口淡入要两三百毫秒，这期间就动的话，
  /// 前一半在淡入里看不清。等的时候停在第一帧的样子（和启动画面一样）。
  static const Duration delay = Duration(milliseconds: 250);

  static double? _armed;

  /// 启动画面上猫（标志图那一块正方形）有多大（dp）。
  ///
  /// 启动画面画的是启动图标的单色层：108 见方，标志图那一块正方形占其中 58.24。
  /// Android 12 起由系统画，不带图标底色的启动图标按 288dp 画；之前是 `launch_background.xml`，
  /// 单色层画成 96dp。读不到系统版本时按 Android 12 以上算。
  static double splashLogoFor(int? sdkInt) {
    const share = 58.24 / 108;
    if (sdkInt != null && sdkInt < 31) return 96 * share;
    return 288 * share;
  }

  /// 冷启动时调用一次：下一次主屏出现时放开场。[sdkInt] 读不到时传 null。
  static void arm({required int? sdkInt}) => _armed = splashLogoFor(sdkInt);

  /// 冷启动时调用：读系统版本（读不到或太慢时按 Android 12 以上算），再 [arm]。
  static Future<void> armFromDevice() async {
    int? sdkInt;
    try {
      sdkInt = (await DeviceInfoPlugin().androidInfo.timeout(const Duration(milliseconds: 300))).version.sdkInt;
    } catch (_) {
      sdkInt = null;
    }
    arm(sdkInt: sdkInt);
  }

  /// 主屏取走开场：返回启动画面上猫的大小；没有要放的开场时返回 null。只能取一次。
  static double? take() {
    final armed = _armed;
    _armed = null;
    return armed;
  }

  /// 测试用：清掉没放的开场。
  @visibleForTesting
  static void debugReset() => _armed = null;
}

/// 开场那一层：盖在主屏上面，不拿焦点、不接点击，读屏不读。
///
/// [progress] 从 0 到 1：底色从启动画面的深蓝渐淡到透明（主屏露出来）；
/// 猫从正中、启动画面上的大小（[from]）移到 [target]（品牌位置的标志），颜色换成 [endColor]。
/// [target] 还没量到时猫停在正中。
class TvIntroLayer extends StatelessWidget {
  const TvIntroLayer({
    super.key,
    required this.progress,
    required this.from,
    required this.target,
    required this.endColor,
  });

  final Animation<double> progress;
  final double from;
  final Rect? target;
  final Color endColor;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final start = Rect.fromCenter(
              center: constraints.biggest.center(Offset.zero),
              width: from,
              height: from,
            );
            return AnimatedBuilder(
              animation: progress,
              builder: (context, _) {
                final t = progress.value;
                final rect = Rect.lerp(start, target ?? start, t)!;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(color: TvIntro.splashBackground.withValues(alpha: 1 - t)),
                    ),
                    Positioned.fromRect(
                      rect: rect,
                      child: SvgPicture.asset(
                        'assets/images/logo.svg',
                        key: const ValueKey('tv-home-intro-logo'),
                        colorFilter: ColorFilter.mode(Color.lerp(TvIntro.splashLogo, endColor, t)!, BlendMode.srcIn),
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

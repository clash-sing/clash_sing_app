import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/src/theme/stable_density.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:material_ui/material_ui.dart';

/// 设计稿的手机宽度。稿子里的字号、间距、圆角都是按这个宽度定的。
const double kDesignWidth = 340;

/// 最多放大到多少。
const double kDesignMaxScale = 1.25;

/// 屏宽到这里为止保持最大比例；再宽就逐步回到 1（到 [kDesignScaleEnd] 为 1）。
/// 小平板和折叠屏内屏多出来的宽度留给内容，不是把手机布局整体放大。
const double kDesignScaleHold = 480;
const double kDesignScaleEnd = 600;

/// 桌面系统（Windows / macOS / Linux）上的字号比例，乘在系统的字号设置之上。
///
/// 稿子的字号按手机定（正文 13、小字 11），桌面显示器的观看距离更远，照搬显得小一号。
/// 只放大字，图标和间距在各自的桌面尺寸里定（见 DesktopLook）。
const double kDesktopTextScale = 1.1;

/// 屏高不到这个值（手机横屏）不放大：内容区本来就矮，放大后更放不下。
const double kDesignMinHeight = 480;

/// 手机布局的上限宽度：到这个宽度就换成桌面布局（见 ResponsiveLayout），不再缩放。
const double kDesignMobileBelow = 720;

/// 放大以后，页面拿到的逻辑宽度不低于这个值。用户把显示调得很大时比例收一点，不挤坏布局。
const double kDesignMinChildWidth = 300;

/// 屏宽 [width]、屏高 [height] 下整套界面放大多少倍。
///
/// [defaultWidth] 是出厂密度下的屏宽（不随系统「显示大小」变）。给了它，比例就按它算：
/// 出厂设置下和设计稿比例一致；用户调大显示（屏宽变小）时比例不跟着缩，界面就变大了。
/// 不给时按当前屏宽算。
double designScaleFor(double width, {double? height, double? defaultWidth}) {
  if (height != null && height < kDesignMinHeight) return 1.0;
  if (width >= kDesignScaleEnd) return 1.0;
  // 出厂密度可疑时不采用：可切分辨率的机型上它对应原生分辨率，换算出的「出厂屏宽」会比
  // 设计宽度还窄，界面会缩回 1 倍。现在的屏宽不窄时，按现在的屏宽算
  final trusted = defaultWidth != null && !(defaultWidth < kDesignWidth && width >= kDesignWidth);
  final base = _taper(trusted ? defaultWidth : width);
  // 页面的逻辑宽度（屏宽 / 比例）不低于 kDesignMinChildWidth
  final most = width / kDesignMinChildWidth;
  return base.clamp(1.0, most < 1.0 ? 1.0 : most);
}

double _taper(double width) {
  if (width >= kDesignScaleEnd) return 1.0;
  final scale = (width / kDesignWidth).clamp(1.0, kDesignMaxScale);
  if (width <= kDesignScaleHold) return scale;
  // 480～600：从最大比例线性回到 1
  final t = (width - kDesignScaleHold) / (kDesignScaleEnd - kDesignScaleHold);
  return kDesignMaxScale + (1.0 - kDesignMaxScale) * t;
}

/// 把手机端的整套界面按屏宽等比放大。
///
/// 稿子按 340 宽画。常见手机是 360～430 宽，照搬数值会让所有东西相对屏幕小一圈。
/// 这里让子树以为屏幕就是 340 宽（MediaQuery 的尺寸、安全区、键盘高度一起换算），
/// 再整体放大到真实屏宽。弹窗、底部面板、二级页面都在子树里，一起放大。
/// 宽屏（桌面布局）不处理；桌面系统上的窄窗口也不处理。
/// 桌面系统上只把字放大 [kDesktopTextScale] 倍。
class DesignScale extends StatelessWidget {
  const DesignScale({super.key, required this.child, this.stableDevicePixelRatio});

  final Widget child;

  /// 出厂像素比。不传时用启动时查到的（[StableDensity]）。
  final double? stableDevicePixelRatio;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final stable = stableDevicePixelRatio ?? StableDensity.instance.devicePixelRatio;
    // 出厂密度下的屏宽：同样的物理像素数，换成出厂像素比
    final defaultWidth = stable == null ? null : mq.size.width * mq.devicePixelRatio / stable;
    // 只在手机系统上放大。桌面窗口可以拖得很窄（Windows 最小 400 宽），那不是手机屏
    final phoneOs = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    final scale = !phoneOs || mq.size.width >= kDesignMobileBelow
        ? 1.0
        : designScaleFor(mq.size.width, height: mq.size.height, defaultWidth: defaultWidth);
    // 比例是 1 时也包同样的结构：旋转屏幕、拖动分屏跨过 1 时不换树形，页面状态不丢
    return MediaQuery(
      data: mq.copyWith(
        size: mq.size / scale,
        devicePixelRatio: mq.devicePixelRatio * scale,
        padding: mq.padding / scale,
        viewPadding: mq.viewPadding / scale,
        viewInsets: mq.viewInsets / scale,
        systemGestureInsets: mq.systemGestureInsets / scale,
        textScaler: phoneOs ? mq.textScaler : TextScaler.linear(mq.textScaler.scale(1) * kDesktopTextScale),
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox(width: mq.size.width / scale, height: mq.size.height / scale, child: child),
      ),
    );
  }
}

/// 手机布局的内容最宽这么多。
const double kMobileContentMaxWidth = 600;

/// 手机布局的页面内容最宽 600、居中。屏宽在 600 和 [kDesignMobileBelow] 之间（小平板竖屏、
/// 折叠屏内屏、手机横屏）时起作用，拼块和文字不会拉成一整行。
///
/// 包的是页面的内容，不是整个导航器：页面底色、弹出层的遮罩仍然盖满整屏。
/// 更宽的屏走桌面布局（桌面壳也复用这些页面），不限制。
class MobileContent extends StatelessWidget {
  const MobileContent({super.key, required this.child, this.shrinkHeight = false, this.wide = false});

  final Widget child;

  /// 高度只占内容那么多。用在页面底部的按钮条上：它不能像页面主体那样撑满整屏。
  final bool shrinkHeight;

  /// 宽窗口下不限宽（日志这类一行很长的内容）。
  final bool wide;

  @override
  Widget build(BuildContext context) {
    // 桌面主框架里的页面靠着侧栏排，宽度由框架或页面自己限（见 [DesktopShellScope]）；整窗的二级页面（添加订阅、全局设置等）
    // 在宽窗口下也限宽居中：表单和按钮拉满一千多像素宽没法用
    final limited = !DesktopShellScope.has(context) &&
        !(wide && MediaQuery.sizeOf(context).width >= kDesignMobileBelow);
    // 几种情况包同样的结构：窗口宽度跨过界线时不换树形，页面状态不丢
    return Center(
      heightFactor: shrinkHeight ? 1 : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: limited ? kMobileContentMaxWidth : double.infinity),
        child: child,
      ),
    );
  }
}

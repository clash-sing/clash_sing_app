import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 界面上的连接阶段。
enum ConnectionPhase { idle, connecting, connected, disconnecting, failed }

/// 电源键能不能当开关用。没有订阅时它是「添加订阅」；但这只在内核停着时才算数：
/// 连着（或正在启停）的时候订阅没了，电源键照实际状态显示，仍然能断开。
bool powerOperable({required int profileId, required ProxyState state}) =>
    profileId > 0 || state is! ProxyStopped;

/// 内核状态对应到哪个阶段。[hasError] 是 VpnState.failure 是否非空
/// （已停止时报过错，还没有再开始连接）。
ConnectionPhase connectionPhaseOf(ProxyState state, {required bool hasError}) => switch (state) {
  ProxyStopped() => hasError ? ConnectionPhase.failed : ConnectionPhase.idle,
  ProxyStarting() => ConnectionPhase.connecting,
  ProxyStarted() => ConnectionPhase.connected,
  ProxyStopping() => ConnectionPhase.disconnecting,
};

/// 「提示去对的地方」用的信号：谁要提示就 fire 一下，被提示的组件监听它。
class Nudge extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// 未连接时点了要连接才能用的东西：让电源键鼓一下。
final Nudge powerNudge = Nudge();

/// 没连接时点了要连接才能用的东西（主页的节点块、节点页的节点和测速）：把人引到电源键上。
///
/// 电源键鼓一下，不弹提示挡着屏幕。鼓一下只有看得见、开着动画的人能收到：系统关了动画时
/// 把 [hint]（「按右下角的电源键连接」）写出来，否则只给读屏播报一句。「右下角」只在手机
/// 主框架里成立；宽屏上写一句话（鼠标操作的平台写「连接后才能用」，和界面上别处的说法一致）。
void hintPower(BuildContext context, String hint) {
  powerNudge.fire();
  if (!MobileShellScope.has(context)) {
    // 宽屏（桌面布局）：连接开关在侧栏里。它鼓一下读屏收不到，所以也写一句
    SnackBarUtil.show(isDesktopPlatform ? S.of(context).connectFirst : S.of(context).startProxyFirst);
    return;
  }
  if (MediaQuery.disableAnimationsOf(context)) {
    SnackBarUtil.show(hint);
  } else {
    SemanticsService.sendAnnouncement(View.of(context), hint, Directionality.of(context));
  }
}

/// 底部栏占的高度（含上下留白），不含系统手势条。各页的滚动内容要在底部留出这么多。
const double kBarClearance = 96;

/// 标记「这里是手机主框架里面」：有悬浮的底部栏和电源键。
///
/// 桌面壳和宽屏复用同一批页面，但没有这条栏：页面据此决定要不要给栏留白，
/// 主页据此决定要不要自己带一个电源键。
class MobileShellScope extends InheritedWidget {
  const MobileShellScope({super.key, required super.child});

  static bool has(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MobileShellScope>() != null;

  @override
  bool updateShouldNotify(MobileShellScope oldWidget) => false;
}

/// 标记「这里是桌面主框架里面」：左边有侧栏，品牌、状态词、电源键都在侧栏里。
///
/// 主页据此不再画自己的页头和电源键；页面自己不居中，靠着侧栏排。页面内容的宽度由框架来限；触控的
/// 平台上页面区到了 [shellTwoPaneMin]，框架不限，排单列的页自己限到 [shellColumnMaxWidth]。
class DesktopShellScope extends InheritedWidget {
  const DesktopShellScope({super.key, this.openLogs, required super.child});

  /// 打开侧栏里的日志页。主页的「看日志」用它：日志不是导航栏里的一页，没有自己的路由。
  final VoidCallback? openLogs;

  static bool has(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopShellScope>() != null;

  static VoidCallback? openLogsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopShellScope>()?.openLogs;

  @override
  bool updateShouldNotify(DesktopShellScope oldWidget) => openLogs != oldWidget.openLogs;
}

/// 带侧栏的框架里，页面区窄于 [shellTwoPaneMin] 时单列内容最宽这么多，靠着侧栏排。
/// 拼块拉满整窗的话，左边的字和右边的箭头、开关隔着一千多像素，对不上是哪一行的。
const double shellColumnMaxWidth = 640;

/// 触控的平台上，侧栏以外的页面区到这个宽度就排两栏（10 寸、7 寸平板横屏；横过来的手机多数不到，
/// 主页另外还要看高度，见 [homeShellLayoutOf]）。
const double shellTwoPaneMin = 700;

/// 触控的平台（平板、横过来的大手机）走带侧栏的框架。鼠标操作的平台有自己的尺寸和版式，不算。
bool touchShellOf(BuildContext context) => !isDesktopPlatform && DesktopShellScope.has(context);

/// 可滚动内容底部要留多少空白：在手机主框架里让开悬浮栏和手势条，否则只留一点边距。
double barClearanceOf(BuildContext context) =>
    (MobileShellScope.has(context) ? kBarClearance : 16) + MediaQuery.paddingOf(context).bottom;

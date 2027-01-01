import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// 二级页面（添加和编辑订阅这类表单）在不同平台上怎么出现。
///
/// 触控的平台：整页推进来，和原来一样。
/// 鼠标操作的平台：一块居中的对话框，后面的界面还在、压暗。窗口够大，没有理由为了填
/// 两三个输入框把整个界面换掉。点外面不关（表单里可能填了东西）；Esc 走页面自己的返回
/// （见 EscToBack），页面不让返回时照样不返回。
class DesktopDialogPage<T> extends Page<T> {
  const DesktopDialogPage({
    required this.child,
    this.maxHeight = 640,
    this.label,
    super.key,
    super.name,
    super.arguments,
  });

  final Widget child;

  /// 这块对话框读给读屏的名字（一般就是里面那一页的标题）：给了，读屏进入时播报它。
  /// 写成函数：名字是界面语言的文案，到对话框自己构建时才取。
  final String Function(BuildContext context)? label;

  /// 对话框最高多高。里面的页面按内容定高时就和内容一样高，撑满的页面（规则列表）是这么高。
  final double maxHeight;

  static const double maxWidth = 520;

  @override
  Route<T> createRoute(BuildContext context) {
    if (!isDesktopPlatform) return MaterialPageRoute<T>(settings: this, builder: (context) => child);
    return DesktopDialogRoute<T>(page: this);
  }
}

/// [DesktopDialogPage] 在鼠标操作的平台上的那条路由。
class DesktopDialogRoute<T> extends PopupRoute<T> {
  DesktopDialogRoute({required DesktopDialogPage<T> page}) : super(settings: page);

  /// 现在开着几块这样的对话框。窗口顶上那一条在导航器外面，压暗的那一层盖不到它：
  /// 它看这个数，自己跟着压暗（见 WindowCaptionBar）。
  static final ValueNotifier<int> open = ValueNotifier(0);

  /// 把 [open] 加上 [delta]（不减到零以下）。
  ///
  /// 页面是声明出来的时候（路由表、Navigator 的 pages），导航器在构建期里调 didPush、didAdd、
  /// dispose。看这个数的部件在导航器外面，构建期里不能让它重画：这时等这一帧结束再改。
  static void publish(int delta) {
    void apply() {
      final next = open.value + delta;
      open.value = next < 0 ? 0 : next;
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  TickerFuture didPush() {
    publish(1);
    return super.didPush();
  }

  @override
  void didAdd() {
    publish(1);
    super.didAdd();
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    if (popped) _release();
    return popped;
  }

  bool _released = false;

  void _release() {
    if (_released) return;
    _released = true;
    publish(-1);
  }

  @override
  void dispose() {
    // 没有经过 didPop 就被撤掉（整棵导航树换掉）时也要还回去
    _release();
    _curved?.dispose();
    super.dispose();
  }

  /// 过渡用的曲线：它在父动画上挂着监听，所以只建一次（父动画换了才重建），路由销毁时释放。
  CurvedAnimation? _curved;

  /// 压暗后面界面的那一层颜色：按当前主题取（深色下浅色那一层几乎看不出）。顶条用同一个。
  static Color scrimOf(BuildContext context) => AppTone.of(context).scrim;

  DesktopDialogPage<T> get _page => settings as DesktopDialogPage<T>;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  // 导航器在根部的主题下面：取它那里的主题
  @override
  Color? get barrierColor {
    final context = navigator?.context;
    return context == null ? null : scrimOf(context);
  }

  // 系统关了动画：直接出现、直接收掉，和顶条的压暗同步
  @override
  Duration get transitionDuration {
    final context = navigator?.context;
    return context != null && MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade;
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final tone = AppTone.of(context);
    final label = _page.label?.call(context);
    // 对读屏是一个对话框：焦点和朗读范围收在里面。有名字时打开就读出名字
    return Semantics(
      scopesRoute: true,
      namesRoute: label != null,
      label: label,
      explicitChildNodes: true,
      child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: _PinnedCenter(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: DesktopDialogPage.maxWidth, maxHeight: _page.maxHeight),
            child: DecoratedBox(
              key: const ValueKey('desktop-dialog-panel'),
              decoration: BoxDecoration(
                color: DesktopLook.sheet(tone, Theme.of(context).brightness),
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                border: Border.fromBorderSide(DesktopLook.edge(tone)),
                boxShadow: [
                  BoxShadow(color: tone.shadow.withValues(alpha: 0.25), blurRadius: 60, offset: const Offset(0, 24)),
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                child: Theme(
                  // 里面的页面自己有一层底色：换成这块面的颜色，不然面里又套一层窗口的底色
                  data: Theme.of(context).copyWith(scaffoldBackgroundColor: Colors.transparent),
                  child: _page.child,
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    if (_curved?.parent != animation) {
      _curved?.dispose();
      _curved = CurvedAnimation(parent: animation, curve: Motion.arrive, reverseCurve: Motion.depart.flipped);
    }
    return FadeTransition(opacity: _curved!, child: child);
  }
}

/// 打开时在正中；之后内容变高、变矮时上边不动，往下长。
///
/// 一直居中的话，点开表单里的一节，那一节的标题会从鼠标底下跑开。往下放不下时才往上让；
/// 窗口改了大小就重新居中。
class _PinnedCenter extends StatefulWidget {
  const _PinnedCenter({required this.child});

  final Widget child;

  @override
  State<_PinnedCenter> createState() => _PinnedCenterState();
}

class _PinnedCenterState extends State<_PinnedCenter> {
  final _pin = _Pin();

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
    delegate: _PinnedCenterDelegate(_pin),
    child: widget.child,
  );
}

/// 上边钉在哪里，和当时的地方有多大。
class _Pin {
  Size? area;
  double top = 0;
}

class _PinnedCenterDelegate extends SingleChildLayoutDelegate {
  const _PinnedCenterDelegate(this.pin);

  final _Pin pin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    if (pin.area != size) {
      pin
        ..area = size
        ..top = (size.height - childSize.height) / 2;
    }
    final lowest = size.height - childSize.height;
    return Offset((size.width - childSize.width) / 2, pin.top > lowest ? lowest : pin.top);
  }

  @override
  bool shouldRelayout(_PinnedCenterDelegate old) => old.pin != pin;
}

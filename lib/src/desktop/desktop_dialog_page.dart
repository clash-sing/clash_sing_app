import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 二级页面（添加和编辑订阅这类表单）在不同平台上怎么出现。
///
/// 触控的平台：整页推进来，和原来一样。
/// 鼠标操作的平台：一块居中的对话框，后面的界面还在、压暗。窗口够大，没有理由为了填
/// 两三个输入框把整个界面换掉。点外面不关（表单里可能填了东西）；Esc 走页面自己的返回
/// （见 EscToBack），页面不让返回时照样不返回。
class DesktopDialogPage<T> extends Page<T> {
  const DesktopDialogPage({required this.child, this.maxHeight = 640, super.key, super.name, super.arguments});

  final Widget child;

  /// 对话框最高多高。字段少的表单给小一点，不留一大片空白。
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

  @override
  TickerFuture didPush() {
    open.value++;
    return super.didPush();
  }

  @override
  void didAdd() {
    open.value++;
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
    if (open.value > 0) open.value--;
  }

  @override
  void dispose() {
    // 没有经过 didPop 就被撤掉（整棵导航树换掉）时也要还回去
    _release();
    super.dispose();
  }

  /// 压暗后面界面的那一层颜色。顶条用同一个。
  static const Color scrim = Color(0x520A0E1E);

  DesktopDialogPage<T> get _page => settings as DesktopDialogPage<T>;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  @override
  Color? get barrierColor => scrim;

  @override
  Duration get transitionDuration => Motion.fade;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final tone = AppTone.of(context);
    // 对读屏是一个对话框：焦点和朗读范围收在里面
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: DesktopDialogPage.maxWidth, maxHeight: _page.maxHeight),
            child: DecoratedBox(
              key: const ValueKey('desktop-dialog-panel'),
              decoration: BoxDecoration(
                color: DesktopLook.sheet(tone, Theme.of(context).brightness),
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                border: Border.fromBorderSide(DesktopLook.edge(tone)),
                boxShadow: const [BoxShadow(color: Color(0x40051A48), blurRadius: 60, offset: Offset(0, 24))],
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
    final curved = CurvedAnimation(parent: animation, curve: Motion.arrive, reverseCurve: Motion.depart);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(curved), child: child),
    );
  }
}

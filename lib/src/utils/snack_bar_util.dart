import 'dart:math' as math;

import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:collection/collection.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// 一句话的提示（悬浮栏上方的一颗胶囊）。
///
/// 样子和别处一致：反色的胶囊（深底浅字）、13 号半粗、按内容定宽居中；从下面浮上来，
/// 点一下就收起。电视上放在右上角、和页头同一行（页面可以用 [TvToastTop] 改到页头下面），
/// 从上面落下来。停留多久按字数算（见 [readTime]），不是固定四秒：一句短话四秒太久，
/// 挡着屏幕。新的提示来了旧的马上让位，不排队。
///
/// 外面仍然是 `ScaffoldMessenger` 的 `SnackBar`（读屏播报、和页面的层级关系都沿用它），
/// 只是把它做成透明的，里面自己画。
class SnackBarUtil {
  /// 带按钮的提示至少留这么久（要来得及按）。
  static const Duration defaultDuration = Duration(seconds: 4);

  /// 当前 ScaffoldMessenger 的 context（位于 MaterialApp 之下，可读 Theme /
  /// Localizations）；未挂载时为 null。
  static BuildContext? get messengerContext => scaffoldMessengerKey.currentContext;

  /// 这句话要留多久：1.4 秒起，每个字再加 70 毫秒，出错的多留半秒；最少两秒，最多八秒
  /// （带操作步骤的长句要来得及读完）。
  static Duration readTime(String message, {bool error = false, bool withAction = false}) {
    final ms = (1400 + message.runes.length * 70 + (error ? 500 : 0)).clamp(2000, error ? 8000 : 7500);
    final time = Duration(milliseconds: ms);
    return withAction && time < defaultDuration ? defaultDuration : time;
  }

  /// 电视上留多久：隔着几米、要先把视线移过去，比手机多留不少。3 秒起，每个字再加 120 毫秒，
  /// 出错的多留 2 秒；最少 5 秒，最多 12 秒。
  static Duration tvReadTime(String message, {bool error = false}) =>
      Duration(milliseconds: (3000 + message.runes.length * 120 + (error ? 2000 : 0)).clamp(5000, 12000));

  static void show(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    _show(context, message, error: false, duration: duration, action: action);
  }

  static void showError(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    _show(context, message, error: true, duration: duration, action: action);
  }

  static void showSuccess(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    // 成功提示和普通提示一个样子。绿色只留给延迟，不用来表示「成功」
    _show(context, message, error: false, success: true, duration: duration, action: action);
  }

  /// 电视上的权限说明：没有按钮，只能靠读，所以不被下一条说明和进度顶掉（见 [permissionNoticeShowing]）。
  /// 已经有一条说明显示着时排在它后面，每条按 [tvReadTime] 留；同一条不重复排。
  /// 别的提示照旧马上替换它，排着的也一起作废。
  /// [context] 是说明所属的页面：轮到它时那一页已经退出了就不显示，接着看再后面的一条。
  static void showPermissionNotice(String message, {BuildContext? context, bool error = false}) {
    if (permissionNoticeShowing) {
      if (_notice!.message == message) return;
      _dropExitedNotices();
      final same = _waitingNotices.firstWhereOrNull((n) => n.message == message);
      if (same == null) {
        _waitingNotices.add((message: message, contexts: {context}, error: error));
      } else {
        // 几处排了同一句：只显示一次，有一处还在就显示
        same.contexts.add(context);
      }
      return;
    }
    final shown = _show(context, message, error: error, notice: true);
    if (shown == null) return;
    _notice = (message: message, toast: shown.toast, messenger: shown.messenger);
    shown.toast.closed.whenComplete(() {
      // 被别的提示替换掉的不接下一条
      if (!identical(_notice?.toast, shown.toast)) return;
      _notice = null;
      _dropExitedNotices();
      if (_waitingNotices.isEmpty) return;
      final next = _waitingNotices.removeAt(0);
      showPermissionNotice(
        next.message,
        context: next.contexts.firstWhereOrNull((c) => c != null && c.mounted),
        error: next.error,
      );
    });
  }

  /// 去掉所属的页面都已经退出的说明；没有说是哪一页的（null）一直留着。
  static void _dropExitedNotices() =>
      _waitingNotices.removeWhere((n) => n.contexts.every((c) => c != null && !c.mounted));

  static ({String message, Object toast, ScaffoldMessengerState messenger})? _notice;
  static final List<({String message, Set<BuildContext?> contexts, bool error})> _waitingNotices = [];

  /// 屏幕上现在是不是电视的权限说明。只是进度的提示不要顶掉它。
  static bool get permissionNoticeShowing => _notice?.messenger.mounted ?? false;

  static ({ScaffoldFeatureController<SnackBar, SnackBarClosedReason> toast, ScaffoldMessengerState messenger})? _show(
    BuildContext? context,
    String message, {
    required bool error,
    bool success = false,
    Duration? duration,
    SnackBarAction? action,
    bool notice = false,
  }) {
    final messenger = context != null && context.mounted
        ? ScaffoldMessenger.of(context)
        : scaffoldMessengerKey.currentState;
    if (messenger == null) return null;
    shownCount++;
    // 电视和手机同一种胶囊，字大一号、留得更久（见 [tvReadTime]）
    final tv = TvDetectService.instance.isTv;
    // 不排队：上一条还在的话直接撤掉
    _notice = null;
    if (!notice) _waitingNotices.clear();
    messenger.removeCurrentSnackBar();
    final capsule = _CapsuleRect();
    final floating = Theme.of(messenger.context).snackBarTheme.behavior == SnackBarBehavior.floating;
    final shown = messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        // 悬浮式的排法和下面的形状、边距按同一次判断定下来。不指定的话，框架每次重建都按提示条所在处的
        // 主题重新决定：显示期间换了主题、或根 Scaffold 外面另有一层提示条主题时，排法和形状对不上。
        // 不是悬浮式时交给框架（形状是整个外层，排法怎么定都对得上）：强定成 fixed 的话，所在处的主题
        // 是悬浮式并定了宽度时框架会报错
        behavior: floating ? SnackBarBehavior.floating : null,
        // 不要框架的关闭按钮：它排在胶囊旁边，胶囊就不在外层正中。这里点一下胶囊就收起
        showCloseIcon: false,
        // 胶囊以外的点击落到下面。不指定的话，没有边距、主题里也没有 insetPadding 时，整块提示条都接住点击
        hitTestBehavior: HitTestBehavior.deferToChild,
        // 外层的形状只盖住胶囊（见 [_CapsuleShape]）：胶囊的样子由里面自己画。外层的 Material
        // 按这个形状判断点击，也按它裁剪。主题里的形状是两端全圆的，按外层的高算圆角，多行时
        // 会把文字两端和右下角的按钮切掉、点不到；整个外层的矩形又会接住胶囊两边透明处的点击。
        // 裁剪保持默认：框架靠外层的裁剪做出入场时从下往上展开的动画，不裁剪就只剩淡入（电视上不用这个动画，见下面）。
        // 胶囊只在悬浮式里水平居中（不是悬浮式时外层里面还有左右安全区）：不是悬浮式就用整个外层
        shape: floating ? _CapsuleShape(capsule) : const RoundedRectangleBorder(),
        // 主题里的底边距是给手机悬浮栏让的位置。宽窗口和鼠标操作的平台（窗口再窄也是带侧栏的
        // 桌面框架）没有悬浮栏：贴近底边（只有悬浮式的提示条能指定边距；主题不是悬浮式时不动）
        // 电视放在右上角：外层从顶到底铺满，胶囊在里面靠右上排（见 [_Toast]），左右留出电视的安全区
        margin: floating && tv
            ? const EdgeInsets.symmetric(horizontal: TvStyle.pageX)
            : floating &&
                (isDesktopPlatform || MediaQuery.sizeOf(messenger.context).width >= desktopBreakpoint)
            ? const EdgeInsets.fromLTRB(14, 0, 14, 16)
            : null,
        // 开着读屏、提示里有按钮：不自己消失。听完一句话再找到按钮、双击，四秒来不及；
        // 由按钮或点一下收起（框架只对交给它的 action 做这件事，这里的按钮是自己画的）
        duration: action != null && MediaQuery.accessibleNavigationOf(messenger.context)
            ? const Duration(days: 1)
            : duration ?? (tv ? tvReadTime(message, error: error) : readTime(message, error: error, withAction: action != null)),
        content: _Toast(
          capsule: capsule,
          message: message,
          error: error,
          action: action,
          tv: tv && floating,
          onDismiss: messenger.hideCurrentSnackBar,
        ),
      ),
      // 电视上不要框架的入场：它从外层底边往上展开，胶囊在外层顶上，要等展开到头才露出来。
      // 入场由胶囊自己做（从上面落下），收起时直接消失
      snackBarAnimationStyle: tv && floating ? AnimationStyle(duration: Duration.zero, reverseDuration: Duration.zero) : null,
    );
    if (action != null) _trackAction(shown);
    return (toast: shown, messenger: messenger);
  }

  /// 记下这条带按钮的提示，它关掉时清掉。
  static void _trackAction(ScaffoldFeatureController<SnackBar, SnackBarClosedReason> shown) {
    _actionToast = shown;
    shown.closed.whenComplete(() {
      if (identical(_actionToast, shown)) _actionToast = null;
    });
  }

  static Object? _actionToast;

  /// 一共弹过多少条。弹完记下这个数，之后数没变，就说明屏幕上还是自己那一条：
  /// 只想收起自己那一条的地方用它（见 [hideIfStill]）。
  static int shownCount = 0;

  /// 第 [count] 条之后没有再弹过别的，才收起当前这一条。
  static void hideIfStill(int count) {
    if (shownCount == count) hideCurrent();
  }

  /// 屏幕上现在是不是一条带按钮的提示（等着人去按）。只是进度的提示不要顶掉它。
  static bool get actionShowing => _actionToast != null;

  /// 收起当前 SnackBar（连接前订阅更新提示完成后使用）。
  static void hideCurrent() {
    scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
  }
}

/// 电视上这一页的提示条离上边多远（默认和页头同一行，见 [SnackBarUtil]）。
///
/// 页头右边有按钮的页面（日志页）套一层，把提示条放到页头下面，不盖住按钮。
class TvToastTop extends InheritedWidget {
  const TvToastTop({super.key, required this.top, required super.child});

  final double top;

  static double? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TvToastTop>()?.top;

  @override
  bool updateShouldNotify(TvToastTop oldWidget) => top != oldWidget.top;
}

/// 胶囊排版后在外层里占的那块矩形：[_CenterAndReport] 写，[_CapsuleShape] 读。
///
/// 同一条提示会同时显示在不止一个 Scaffold 上（换页的过程中新旧两页都有；桌面上打开对话框式的
/// 页面时，底下主页面的 Scaffold 也还在）。每一份有自己的外层，外层不一样宽时胶囊也不一样宽，
/// 所以按份记：键是这一份外层的 [RenderPhysicalShape]。不用 GlobalKey：同一个 GlobalKey
/// 不能在树里出现两次。
class _CapsuleRect {
  final Map<RenderPhysicalShape, Rect> _byOuter = {};

  /// 尺寸是 [size] 的那一份外层里，胶囊占的矩形（相对外层的左上角）；还没排版时是 null。
  ///
  /// 形状只拿得到外层的尺寸，按尺寸找是哪一份。一样大的几份胶囊一般也占同一块；不一样时（几份
  /// 所在处的文字比例不同，胶囊不一样宽；电视上两页的 [TvToastTop] 不同，胶囊离上边不一样远）
  /// 取盖住每一份的矩形：有的那份旁边多接住一点点击，也不能把别的那份胶囊裁掉。
  Rect? rectFor(Size size) {
    Rect? all;
    for (final MapEntry(key: outer, value: rect) in _byOuter.entries) {
      if (outer.hasSize && outer.size == size) all = all?.expandToInclude(rect) ?? rect;
    }
    return all;
  }
}

/// 外层 SnackBar 的形状：外层里胶囊所在的那一块矩形。
///
/// 外层是通栏的（窗口宽度减去边距），胶囊按内容定宽、在外层里水平居中、上下撑满（电视上外层
/// 从顶到底铺满，胶囊在右上角，见 [_Toast]）。外层的
/// Material 按形状判断点击：形状是整个外层时，胶囊两边透明的地方也接住点击，压在下面的东西
/// （桌面侧栏底部的连接开关、页面最下面一行）点不到。只盖住胶囊，胶囊以外的点击就落到下面。
/// 胶囊在哪、多宽要等排版之后才知道（形状在排版之后的绘制、命中判断时才用），从 [capsule] 读；
/// 还没排版时退回整个外层。外层算出路径就留着，外层的尺寸不变就不重算：胶囊的矩形变了时由
/// [_RenderCenterAndReport] 给外层换一个新的形状，让它重算。外层的 Material 重建时会把形状换回
/// 提示条上那一个（几份共用），这时按外层的尺寸找到自己那一份（见 [_CapsuleRect.rectFor]）。
///
/// 左右各多盖 1 像素：胶囊的宽度一般是小数，边缘那一列像素是半透明的抗锯齿，裁剪正好落在边上
/// 会把它切掉。这 1 像素点下去什么也不发生（不收起，也不落到下面）。
class _CapsuleShape extends ShapeBorder {
  const _CapsuleShape(this.capsule);

  final _CapsuleRect capsule;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final at = capsule.rectFor(rect.size)?.shift(rect.topLeft);
    if (at == null) return Path()..addRect(rect);
    return Path()
      ..addRect(Rect.fromLTRB(math.max(at.left - 1, rect.left), at.top, math.min(at.right + 1, rect.right), at.bottom));
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.capsule,
    required this.message,
    required this.error,
    required this.action,
    required this.onDismiss,
    this.tv = false,
  });

  /// 电视上：字和胶囊都大一号，放在右上角、从上面落下来。
  final bool tv;

  /// 胶囊排版后把它占的矩形写在这里：外层的形状按它算（见 [_CapsuleShape]）。
  final _CapsuleRect capsule;

  final String message;
  final bool error;
  final SnackBarAction? action;
  final VoidCallback onDismiss;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.fade);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.arrive);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // 系统关了动画：直接在位
    MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final action = widget.action;
    final tv = widget.tv;
    final text = TextStyle(fontSize: tv ? 16 : 13, height: 1.35, fontWeight: FontWeight.w600, color: tone.page);
    // 最多 8 行：带操作步骤的长句（去哪里打开通知权限）在窄屏、大字号下 4 行排不完
    final message = Text(widget.message, maxLines: 8, overflow: TextOverflow.ellipsis, style: text);
    // 不带按钮时，叹号放进第一行行高那么高的一格里居中（不矮于叹号本身）
    final lineHeight = MediaQuery.textScalerOf(context).scale(text.fontSize!) * text.height!;
    final markSize = tv ? 22.0 : 18.0;
    Widget firstLine(Widget mark) =>
        action != null ? mark : SizedBox(height: lineHeight < markSize ? markSize : lineHeight, child: Center(child: mark));
    // 手机：从下面浮上来；电视：从上面落下来
    final rise = tv ? -_tvDrop : 10.0;
    final capsule = AnimatedBuilder(
        animation: _t,
        builder: (context, child) => Opacity(
          opacity: _t.value.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, rise * (1 - _t.value)), child: child),
        ),
        child: GestureDetector(
          // 点一下就收起。读屏不需要这个动作（提示会自己走），不进语义
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tv ? 640 : 420),
            child: DecoratedBox(
              key: const ValueKey('toast'),
              decoration: ShapeDecoration(
                color: tone.ink,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(tv ? 26 : 22))),
              ),
              child: Padding(
                // 带按钮时外面上下不留白：按钮自己高 48（可点的范围），单行时胶囊就是 48 高；
                // 文字的上下留白在里面给（见下）
                padding: tv
                    ? EdgeInsets.fromLTRB(widget.error ? 16 : 24, action == null ? 14 : 0, action == null ? 24 : 6, action == null ? 14 : 0)
                    : EdgeInsets.fromLTRB(widget.error ? 12 : 18, action == null ? 11 : 0, action == null ? 18 : 4, action == null ? 11 : 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  // 出错的：叹号对着第一行文字。居中排的话，多行时叹号会落到整块的中间。
                  // 带按钮时按基线排；不带按钮时顶对齐，叹号在第一行的行高里居中（按基线排的话，
                  // 叹号和文字的基线位置不同，单行时整行高出 18，叹号也偏下）
                  crossAxisAlignment: !widget.error
                      ? CrossAxisAlignment.center
                      : action == null
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (widget.error) ...[
                      // 出错的：前面一个叹号。不用红色的底（红色只留给延迟和连接失败的电源键）
                      firstLine(
                        Container(
                          key: const ValueKey('toast-error-mark'),
                          width: markSize,
                          height: markSize,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(shape: const CircleBorder(), color: tone.page),
                          // 装饰：读屏只读后面那句话
                          child: ExcludeSemantics(
                            child: Text(
                              '!',
                              style: TextStyle(fontSize: tv ? 15 : 12, height: 1, fontWeight: FontWeight.w800, color: tone.ink),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: tv ? 10 : 8),
                    ],
                    if (action == null)
                      Flexible(child: message)
                    else
                      Flexible(
                        // 一行放得下：文案、按钮并排。放不下（文案长、英文、字号大）：文案占满一行往下折，
                        // 按钮换到下一行靠右——不挤文案，也不截断它
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            // 文字自己带上下留白：单行时 18 + 22 = 40，胶囊由按钮撑到 48；
                            // 多行时文字不贴着胶囊的边
                            Padding(padding: const EdgeInsets.symmetric(vertical: 11), child: message),
                            TextButton(
                              onPressed: () {
                                widget.onDismiss();
                                action.onPressed();
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: tone.page,
                                minimumSize: const Size(48, 48),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                textStyle: TextStyle(fontSize: tv ? 16 : 13, fontWeight: FontWeight.w800),
                              ),
                              child: Text(action.label),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    if (!tv) {
      // 居中，并把胶囊的矩形报给外层的形状（位移、淡入不改变它）
      return _CenterAndReport(into: widget.capsule, child: capsule);
    }
    // 电视：外层从页面顶上铺到底（框架把悬浮的提示条排在底边上），胶囊排在右上角，离上 [top]。
    // 胶囊上面留出落下来的那一段算在胶囊里（入场的中途不被外层的形状裁掉），再往上的空白不算
    final top = TvToastTop.maybeOf(context) ?? TvStyle.pageTop;
    final media = MediaQuery.of(context);
    final height = media.size.height - math.max(media.viewPadding.bottom, media.viewInsets.bottom);
    return SizedBox(
      height: height,
      child: _CenterAndReport(
        into: widget.capsule,
        alignment: Alignment.topRight,
        skipTop: math.max(0, top - _tvDrop),
        child: Padding(padding: EdgeInsets.only(top: top), child: capsule),
      ),
    );
  }

  /// 电视上落下来的距离。
  static const double _tvDrop = 10;
}

/// 和 [Center] 一样把子节点放在中间（或按 [alignment] 排）；排版后把子节点占的矩形按这一份外层
/// 写进 [into]。它自己要在外层的左上角（中间没有别的位移），写进去的矩形才是相对外层的。
class _CenterAndReport extends Align {
  const _CenterAndReport({required this.into, super.alignment, this.skipTop = 0, required super.child});

  final _CapsuleRect into;

  /// 子节点顶上这么高的一截不算在胶囊里（电视上：子节点顶上是到页面上边的空白）。
  final double skipTop;

  @override
  RenderPositionedBox createRenderObject(BuildContext context) =>
      _RenderCenterAndReport(into, skipTop, alignment: alignment, textDirection: Directionality.maybeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderPositionedBox renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderCenterAndReport)
      ..into = into
      ..skipTop = skipTop;
  }
}

class _RenderCenterAndReport extends RenderPositionedBox {
  _RenderCenterAndReport(this.into, this._skipTop, {super.alignment, super.textDirection});

  _CapsuleRect into;

  double get skipTop => _skipTop;
  double _skipTop;
  set skipTop(double value) {
    if (value == _skipTop) return;
    _skipTop = value;
    markNeedsLayout();
  }

  /// 这一份的外层：往上第一个 [RenderPhysicalShape]，它按 [into] 定形状时才记。
  RenderPhysicalShape? _outer;

  @override
  void performLayout() {
    super.performLayout();
    final capsule = child;
    if (capsule == null || !capsule.hasSize) return;
    // 往上第一个 RenderPhysicalShape 就是提示条的外层（胶囊和它之间没有别的）；它不按 [into] 定形状
    // （不是悬浮式，用的是整个外层）就不用记
    RenderObject? node = parent;
    while (node != null && node is! RenderPhysicalShape) {
      node = node.parent;
    }
    final outer = node is RenderPhysicalShape && _shapedBy(node, into) ? node : null;
    if (!identical(outer, _outer)) {
      _forget();
      _outer = outer;
    }
    final at = (capsule.parentData! as BoxParentData).offset & capsule.size;
    final rect = Rect.fromLTRB(at.left, math.min(at.top + skipTop, at.bottom), at.right, at.bottom);
    if (outer == null || into._byOuter[outer] == rect) return;
    into._byOuter[outer] = rect;
    // 外层的路径算过就留着，只在外层尺寸变了、或换了形状时重算。胶囊变宽变窄、挪了位置而外层没变时（带按钮的
    // 单行提示，字号变了），换一个新的形状让它按新矩形重算：形状按实例比较，新实例才会重算
    final old = outer.clipper;
    outer.clipper = ShapeBorderClipper(
      shape: _CapsuleShape(into),
      textDirection: old is ShapeBorderClipper ? old.textDirection : null,
    );
  }

  static bool _shapedBy(RenderPhysicalShape node, _CapsuleRect into) {
    final clipper = node.clipper;
    if (clipper is! ShapeBorderClipper) return false;
    final shape = clipper.shape;
    return shape is _CapsuleShape && identical(shape.capsule, into);
  }

  void _forget() {
    final outer = _outer;
    if (outer != null) into._byOuter.remove(outer);
    _outer = null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    // 离开树时删掉了这一份的宽度。挪到别的父节点下、约束没变时不会重新排版，要自己要一次
    markNeedsLayout();
  }

  @override
  void detach() {
    _forget();
    super.detach();
  }
}

import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:material_ui/material_ui.dart';

/// 一句话的提示（悬浮栏上方的一颗胶囊）。
///
/// 样子和别处一致：反色的胶囊（深底浅字）、13 号半粗、按内容定宽居中；从下面浮上来，
/// 点一下就收起。停留多久按字数算（见 [readTime]），不是固定四秒：一句短话四秒太久，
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

  static void show(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    _show(context, message, error: false, duration: duration, action: action);
  }

  static void showError(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    _show(context, message, error: true, duration: duration, action: action);
  }

  static void showSuccess(String message, {BuildContext? context, Duration? duration, SnackBarAction? action}) {
    // 成功提示和普通提示一个样子。绿色只留给延迟，不用来表示「成功」（TV 保持原来的绿色）
    _show(context, message, error: false, success: true, duration: duration, action: action);
  }

  static void _show(
    BuildContext? context,
    String message, {
    required bool error,
    bool success = false,
    Duration? duration,
    SnackBarAction? action,
  }) {
    final messenger = context != null && context.mounted
        ? ScaffoldMessenger.of(context)
        : scaffoldMessengerKey.currentState;
    if (messenger == null) return;
    shownCount++;
    // TV 保持原来的提示条（系统的 SnackBar、固定时长、排队）：新的样子没有在 TV 上验证过
    if (TvDetectService.instance.isTv) {
      final scheme = Theme.of(messenger.context).colorScheme;
      final queued = messenger.showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: error
                ? TextStyle(color: scheme.onErrorContainer)
                : success
                ? const TextStyle(color: Colors.white)
                : null,
          ),
          backgroundColor: error
              ? scheme.errorContainer
              : success
              ? Colors.green.shade700
              : null,
          duration: duration ?? defaultDuration,
          action: action,
        ),
      );
      if (action != null) _trackAction(queued);
      return;
    }
    // 不排队：上一条还在的话直接撤掉
    messenger.removeCurrentSnackBar();
    final shown = messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        // 外层是矩形：胶囊的形状由里面自己画。主题里的形状是两端全圆的，按外层的高算圆角，
        // 多行时会把文字两端和右下角的按钮切掉；而且外层的 Material 按这个形状判断点击
        // （和裁不裁剪无关），圆角外面的文字和按钮看得见却点不到。矩形的命中范围是整个外层。
        // 裁剪保持默认：框架靠外层的裁剪做出入场时从下往上展开的动画，不裁剪就只剩淡入
        shape: const RoundedRectangleBorder(),
        // 主题里的底边距是给手机悬浮栏让的位置。宽窗口是桌面布局，没有悬浮栏：贴近底边
        // （只有悬浮式的提示条能指定边距；主题不是悬浮式时不动）
        margin: Theme.of(messenger.context).snackBarTheme.behavior == SnackBarBehavior.floating &&
                MediaQuery.sizeOf(messenger.context).width >= desktopBreakpoint
            ? const EdgeInsets.fromLTRB(14, 0, 14, 16)
            : null,
        // 开着读屏、提示里有按钮：不自己消失。听完一句话再找到按钮、双击，四秒来不及；
        // 由按钮或点一下收起（框架只对交给它的 action 做这件事，这里的按钮是自己画的）
        duration: action != null && MediaQuery.accessibleNavigationOf(messenger.context)
            ? const Duration(days: 1)
            : duration ?? readTime(message, error: error, withAction: action != null),
        content: _Toast(message: message, error: error, action: action, onDismiss: messenger.hideCurrentSnackBar),
      ),
    );
    if (action != null) _trackAction(shown);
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

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.error, required this.action, required this.onDismiss});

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
    final text = TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: tone.page);
    // 最多 8 行：带操作步骤的长句（去哪里打开通知权限）在窄屏、大字号下 4 行排不完
    final message = Text(widget.message, maxLines: 8, overflow: TextOverflow.ellipsis, style: text);
    // 不带按钮时，叹号放进第一行行高那么高的一格里居中（不矮于叹号本身）
    final lineHeight = MediaQuery.textScalerOf(context).scale(text.fontSize!) * text.height!;
    Widget firstLine(Widget mark) =>
        action != null ? mark : SizedBox(height: lineHeight < 18 ? 18 : lineHeight, child: Center(child: mark));
    return Center(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, child) => Opacity(
          opacity: _t.value.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, 10 * (1 - _t.value)), child: child),
        ),
        child: GestureDetector(
          // 点一下就收起。读屏不需要这个动作（提示会自己走），不进语义
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              key: const ValueKey('toast'),
              decoration: ShapeDecoration(
                color: tone.ink,
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(22))),
              ),
              child: Padding(
                // 带按钮时外面上下不留白：按钮自己高 48（可点的范围），单行时胶囊就是 48 高；
                // 文字的上下留白在里面给（见下）
                padding: EdgeInsets.fromLTRB(widget.error ? 12 : 18, action == null ? 11 : 0, action == null ? 18 : 4, action == null ? 11 : 0),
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
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(shape: const CircleBorder(), color: tone.page),
                          // 装饰：读屏只读后面那句话
                          child: ExcludeSemantics(
                            child: Text(
                              '!',
                              style: TextStyle(fontSize: 12, height: 1, fontWeight: FontWeight.w800, color: tone.ink),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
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
      ),
    );
  }
}

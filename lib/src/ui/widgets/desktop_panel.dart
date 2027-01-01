import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上打开一块小对话框。[builder] 给的一般是 [DesktopPanel]。
///
/// 窗口顶上那一条在导航器外面，压暗的那一层盖不到它：开着的时候记一个数，它自己跟着压暗
/// （见 [DesktopDialogRoute.open]）。直接用 showDialog 的话，顶条会亮着。
Future<T?> showDesktopDialog<T>(
  BuildContext context, {
  bool barrierDismissible = true,
  required WidgetBuilder builder,
}) async {
  DesktopDialogRoute.publish(1);
  var open = true;
  void release() {
    if (!open) return;
    open = false;
    DesktopDialogRoute.publish(-1);
  }

  try {
    return await showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: barrierDismissible,
      barrierColor: DesktopDialogRoute.scrimOf(context),
      // 系统关了动画：直接出现、直接收掉，和顶条的压暗同步
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : AnimationStyle(duration: Motion.fade, reverseDuration: Motion.fade),
      // 所在的导航器整个被拆掉时对话框没有关闭这一步，下面的 finally 不会跑：它自己没了的时候也还
      builder: (_) => _OnGone(release, child: Builder(builder: builder)),
    );
  } finally {
    release();
  }
}

/// 从界面上撤掉时叫 [onGone]。
class _OnGone extends StatefulWidget {
  const _OnGone(this.onGone, {required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_OnGone> createState() => _OnGoneState();
}

class _OnGoneState extends State<_OnGone> {
  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 小对话框的那块面板：标题，说明或别的内容，右下角一排键。
class DesktopPanel extends StatelessWidget {
  const DesktopPanel({
    super.key,
    required this.name,
    required this.title,
    this.message,
    this.content,
    this.actions = const [],
    this.maxWidth = 360,
  });

  /// 这块对话框的代号：面板的 key 是「代号-panel」，读屏那一层是「代号-route」。
  final String name;
  final String title;

  /// 标题下面的一段说明。
  final String? message;

  /// 说明以外的内容，排在说明下面。
  final Widget? content;

  /// 右下角的键（见 [DesktopPanelActions]）。
  final List<DesktopPanelButton> actions;
  final double maxWidth;

  /// 右边的内边距里给滚动条的那一份。
  static const double _scrollbar = 12;

  /// 标题里「」」后面紧跟着问号（删除「某某」？）：两个全角标点各占一个字宽，挨着时中间空出一大块。
  /// 「」」只留半个字宽，和正文里别的字与标点之间一样紧。
  Widget _title(BuildContext context, TextStyle style) {
    final parts = title.split('」？');
    if (parts.length == 1) return Text(title, style: style);
    // 字距不跟着系统字号放大，自己乘
    final tight = TextStyle(letterSpacing: -MediaQuery.textScalerOf(context).scale(style.fontSize!) / 2);
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) ...[TextSpan(text: '」', style: tight), const TextSpan(text: '？')],
            TextSpan(text: part),
          ],
        ],
      ),
      style: style,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final message = this.message;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Material(
            key: ValueKey('$name-panel'),
            color: DesktopLook.sheet(tone, Theme.of(context).brightness),
            elevation: 12,
            shadowColor: tone.shadow.withValues(alpha: 0.4),
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              side: DesktopLook.edge(tone),
            ),
            // 对读屏是一个有名字的对话框：打开时读出标题，不是只读到落了焦点的那颗键
            child: Semantics(
              key: ValueKey('$name-route'),
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  DesktopLook.dialogInset,
                  DesktopLook.dialogInset,
                  DesktopLook.dialogInset - _scrollbar,
                  DesktopLook.dialogInset,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 标题和内容放不下时自己滚动，键留在下面：说明里带着很长的名字、字号很大、
                    // 窗口很矮时不把键挤到窗口外面。放不下时滚动条一直显示（不只在滚动、悬停时；Mac 上照系统设置），
                    // 被切在两行之间时也看得出下面还有；Mac 上靠下沿渐隐。右边的内边距有 [_scrollbar] 挪进滚动区里，
                    // 一直显示的滑块落在这段空白里，不压在内容最右边；下面那排键也留出同样多，位置不变
                    Flexible(
                      child: ScrollbarTheme(
                        data: ScrollbarTheme.of(context).copyWith(thumbVisibility: overflowThumbVisibility),
                        child: BottomFade.onMac(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(right: _scrollbar),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  header: true,
                                  child: _title(context, DesktopLook.dialogTitle(tone)),
                                ),
                                if (message != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(message, style: TextStyle(fontSize: 13, height: 1.5, color: tone.mut)),
                                  ),
                                ?content,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Padding(padding: const EdgeInsets.only(right: _scrollbar), child: DesktopPanelActions(actions)),
                    ],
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

/// 对话框右下角的一排键：一样高、一样宽（跟着最长的那个词，最窄 [minWidth]），靠右。
/// 照最长的词取齐后一行放不下时，各按自己的词取宽度；还放不下（字号很大）就换行，仍一样宽，先后不变。
class DesktopPanelActions extends StatelessWidget {
  const DesktopPanelActions(this.actions, {super.key});

  static const double minWidth = 80;
  static const double _gap = 8;

  /// 按「取消在前、主动作在后」写；先后按平台的习惯排（见 [dialogActions]）。
  final List<DesktopPanelButton> actions;

  @override
  Widget build(BuildContext context) {
    final widths = [for (final action in actions) math.max(minWidth, action._widthIn(context))];
    final widest = widths.fold(minWidth, math.max);
    final gaps = _gap * (actions.length - 1);
    final even = widest * actions.length + gaps;
    final own = widths.fold(gaps, (sum, width) => sum + width);
    return LayoutBuilder(
      builder: (context, box) => Align(
        alignment: AlignmentDirectional.centerEnd,
        heightFactor: 1,
        child: _ActionWidth(
          width: even > box.maxWidth && own <= box.maxWidth ? minWidth : math.min(widest, box.maxWidth),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: _gap,
            runSpacing: _gap,
            children: dialogActions(actions),
          ),
        ),
      ),
    );
  }
}

/// 这一排里每颗键最窄多少，告诉里面的键。
class _ActionWidth extends InheritedWidget {
  const _ActionWidth({required this.width, required super.child});

  final double width;

  @override
  bool updateShouldNotify(_ActionWidth oldWidget) => width != oldWidget.width;
}

/// [DesktopPanelActions] 里的一颗键。
class DesktopPanelButton extends StatelessWidget {
  const DesktopPanelButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
    this.autofocus = false,
    this.hidden = false,
  });

  final String label;

  /// 不画、不能点、键盘也到不了，位置留着：别的键不挪动。
  final bool hidden;

  /// 为空就是现在不能点（正在保存、必填的还空着）：底比次要的键淡一档，字是次要色。
  final VoidCallback? onTap;

  /// 主动作：深蓝的底；[destructive] 时是红底。其余是填充色的底。
  final bool primary;
  final bool destructive;
  final bool autofocus;

  /// 这颗键按自己的词排出来多宽。
  double _widthIn(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(CapsuleLabel.styleOf(_size, AppTone.of(context).ink)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + _size.padding.horizontal;
    painter.dispose();
    return width.ceilToDouble();
  }

  static const _size = CapsuleSize.header;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final (color, ink) = onTap == null
        ? (DesktopLook.disabledFill(tone), tone.mut)
        : !primary
        ? (DesktopLook.fill(tone), tone.ink)
        : destructive
        ? (tone.bad, tone.page)
        : (tone.sel, tone.onSel);
    final button = Capsule(
      size: _size,
      // 这一排换行排、高度不写死：键跟着系统字号长高，字不贴到上下边
      ghost: false,
      minWidth: context.dependOnInheritedWidgetOfExactType<_ActionWidth>()?.width,
      color: color,
      autofocus: autofocus,
      onTap: onTap,
      child: CapsuleLabel(label, size: _size, color: ink),
    );
    return Visibility(
      visible: !hidden,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: button,
    );
  }
}

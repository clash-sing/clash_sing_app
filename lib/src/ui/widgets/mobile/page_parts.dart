import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 页面左上角的大标题，右边可以放几个圆形图标按钮。
///
/// 中文标题用粗体、不加宽；特粗只留给数字和拉丁字母。
class PageTitle extends StatelessWidget {
  const PageTitle({
    super.key,
    required this.title,
    this.actions = const [],
    this.leading,
  });

  final String title;
  final List<Widget> actions;
  final Widget? leading;

  /// 标题栏比页面内容每边宽出这么多：放它的地方左右边距用「页面边距 − edgeInset」。
  /// 这样最靠边的圆形按钮可点的 48 整个在标题栏里面（都能点到），看得见的圆和下面的块对齐。
  static const double edgeInset = 5;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final cjk = CjkLift.hasCjk(title);
    return ConstrainedBox(
      // 最少 48（鼠标操作的平台 40）；系统字号放大时跟着长高，不裁字
      constraints: BoxConstraints(minHeight: isDesktopPlatform ? 40 : 48),
      child: Row(
        children: [
          if (leading != null) ...[
            _atEdge(leading!, left: true),
            const SizedBox(width: 8),
          ] else
            const SizedBox(width: 2 + edgeInset),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final base = TextStyle(
                  // 鼠标操作的平台上整页收紧：标题跟着小一号
                  fontSize: isDesktopPlatform ? (leading == null ? 20 : 16) : (leading == null ? 24 : 19),
                  height: 1.25,
                  color: tone.ink,
                  fontWeight: cjk ? FontWeight.w700 : FontWeight.w800,
                  letterSpacing: cjk ? 0.5 : -0.2,
                );
                // 旁边有返回键或动作时标题可能很窄（英文、字号调大）：先缩小，再不行折两行，
                // 不一上来就省略。放得下时和原来一样
                final (style, lines) = leading == null && actions.isEmpty
                    ? (base, 1)
                    : fitLineStyle(context, title, base, box.maxWidth, twoLines: true);
                // 标题和两边的圆形按钮在同一行：汉字上提，和按钮的中心对齐
                return CjkLift(
                  text: title,
                  fontSize: style.fontSize!,
                  child: Text(title, maxLines: lines, overflow: TextOverflow.ellipsis, style: style),
                );
              },
            ),
          ),
          for (final (i, a) in actions.indexed) ...[
            const SizedBox(width: 6),
            i == actions.length - 1 ? _atEdge(a, left: false) : a,
          ],
          if (actions.isEmpty) const SizedBox(width: edgeInset),
        ],
      ),
    );
  }
}

/// 标题栏最靠边的那一个：圆形按钮（看得见的圆 38、可点 48）直接贴着标题栏的边，圆的边
/// 正好落在页面内容的边上；别的（带字的胶囊等）缩进 [PageTitle.edgeInset]，同样对齐。
Widget _atEdge(Widget item, {required bool left}) => item is RoundIconButton && item.size == 38
    // 鼠标的尺寸下圆是 30、可点 36，四周只多出 3：补上差的 2，圆的边仍落在内容的边上
    ? (isDesktopPlatform
          ? Padding(padding: EdgeInsets.only(left: left ? 2 : 0, right: left ? 0 : 2), child: item)
          : item)
    : Padding(
        padding: EdgeInsets.only(left: left ? PageTitle.edgeInset : 0, right: left ? 0 : PageTitle.edgeInset),
        child: item,
      );

/// 圆形图标按钮：看得见的圆是 38，可点的范围至少 48。鼠标操作的平台上圆是 30，可点 36。
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.primary = false,
    this.size = 38,
    this.color,
    this.iconColor,
    this.child,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  /// 深蓝底的主要按钮（例如添加）。
  final bool primary;
  final double size;
  final Color? color;
  final Color? iconColor;

  /// 用它代替图标（例如会转的图标）。
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    // 鼠标操作的平台：看得见的圆小 8（最小 24），可点的范围 36
    final size = !isDesktopPlatform || this.size <= 24 ? this.size : (this.size - 8 < 24 ? 24.0 : this.size - 8);
    final least = pointerExtent(48);
    final touch = size < least ? least : size;
    return Tooltip(
      message: tooltip,
      // 读屏名称已经在按钮上：提示文字不再单独挂一个同名节点
      excludeFromSemantics: true,
      child: Pressable(
        focusRadius: const BorderRadius.all(Radius.circular(999)),
        scale: 0.92,
        onTap: onTap,
        semanticLabel: tooltip,
        child: SizedBox(
          width: touch,
          height: touch,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color ?? (primary ? tone.sel : tone.card),
              ),
              child:
                  child ??
                  Icon(
                    icon,
                    size: size * 0.53,
                    color: iconColor ?? (primary ? tone.onSel : tone.ink),
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 「还没有订阅」：一个订阅都没有时，主页和订阅页各只有这一块，点它去添加。
///
/// 没有订阅时按电源键也是去添加订阅（见主框架）。
class NoSubscriptionTile extends StatelessWidget {
  const NoSubscriptionTile({super.key});

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    return Tile(
        key: const ValueKey('empty-tile'),
        radius: tileRadius(index: 0, count: 1),
        padding: const EdgeInsets.fromLTRB(18, 22, 12, 22),
        onTap: () => context.push(AppRouter.editSub),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.noSubscriptionsYet,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tone.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.addOneToConnect,
                    style: TextStyle(fontSize: 11, color: tone.mut),
                  ),
                ],
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tone.sel,
              ),
              child: Icon(CsIcons.add, size: 22, color: tone.onSel),
            ),
          ],
        ),
    );
  }
}

/// 鼠标操作的平台上的空状态：一句标题、一句说明、一颗带字的实心按钮，三样居中。
///
/// 节点页和订阅页在还没有订阅时都用它，按钮的样子和主页那颗「添加订阅」一致：
/// 同一个动作在三页上是同一种东西。
class EmptyAction extends StatelessWidget {
  const EmptyAction({
    super.key,
    required this.title,
    this.tip,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
    this.bottomInset = 40,
  });

  final String title;
  final String? tip;
  final Key actionKey;
  final String actionLabel;
  final VoidCallback onAction;

  /// 下面留多少：内容看起来在页面中间偏上一点。
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final tip = this.tip;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, bottomInset),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
            ),
            if (tip != null) ...[
              const SizedBox(height: 4),
              Text(tip, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: tone.mut)),
            ],
            const SizedBox(height: 16),
            Capsule(
              key: actionKey,
              size: CapsuleSize.header,
              grow: false,
              color: tone.sel,
              onTap: onAction,
              child: CapsuleLabel(actionLabel, size: CapsuleSize.header, color: tone.onSel),
            ),
          ],
        ),
      ),
    );
  }
}

/// 「下三角」的选项：从底部升起一个面板，里面是一组拼块，当前项是深蓝。
///
/// 选了返回一条记录（值本身可以是 null，例如「跟随系统」）；没选就关掉返回 null。
/// 给了 [anchor]（点的是哪一行）时，鼠标操作的平台上改成在那一行右边原地出下拉菜单。
Future<(T,)?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  required T selected,
  BuildContext? anchor,
}) async {
  // 鼠标操作的平台、知道是哪一行点的：在那一行右边原地出下拉菜单，不从底部弹面板
  if (isDesktopPlatform && anchor != null) {
    (T,)? picked;
    await showMenuBelow(anchor, [
      for (final (value, label) in options)
        ContextMenuItem(label: label, checked: value == selected, onSelected: () => picked = (value,)),
    ], alignEnd: true);
    return picked;
  }
  if (!context.mounted) return null;
  return showModalBottomSheet<(T,)>(
    context: context,
    // 从整屏弹出：页面自己的导航器在悬浮底部栏后面，面板会被底部栏盖住
    useRootNavigator: true,
    isScrollControlled: true,
    // 选项多、屏幕矮时面板会铺满：标题留在顶部系统栏下面
    useSafeArea: true,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tone.ink,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: TileColumn(
                    children: [
                      for (final (value, label) in options)
                        (radius) {
                          final on = value == selected;
                          return Tile(
                            radius: radius,
                            color: on ? tone.sel : tone.card,
                            selected: on,
                            onTap: () => Navigator.pop(sheetContext, (value,)),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: on ? tone.onSel : tone.ink,
                                    ),
                                  ),
                                ),
                                if (on)
                                  Icon(
                                    CsIcons.check,
                                    size: 20,
                                    color: tone.onSel,
                                  ),
                              ],
                            ),
                          );
                        },
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// [active] 期间一直转；停的时候把这一圈转完再停，不会突然定住。
class SpinWhile extends StatefulWidget {
  const SpinWhile({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<SpinWhile> createState() => _SpinWhileState();
}

class _SpinWhileState extends State<SpinWhile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.spin);

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed && widget.active && mounted && !_still) _c.forward(from: 0);
    });
  }

  /// 系统关闭了动画：不转。框架在这种情况下会把时长缩到 5%，照常启动反而转得飞快。
  bool _still = false;

  void _sync() {
    if (_still) {
      _c.stop();
      _c.value = 0;
    } else if (widget.active && !_c.isAnimating) {
      _c.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(SpinWhile old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _c.drive(CurveTween(curve: Motion.slide)),
    child: widget.child,
  );
}

/// 开关：轨道 44×26，圆钮 20。开是深蓝轨道，关是灰轨道；圆钮 200ms 滑过去。
///
/// 只负责画；点击由它所在的那一块拼块处理（整块能点）。
class CsSwitch extends StatelessWidget {
  const CsSwitch({super.key, required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    // 读屏报「已开启 / 已关闭」；它所在的那一行（ListTile）会把这个状态并进去
    return Semantics(
      toggled: value,
      child: _track(tone),
    );
  }

  Widget _track(AppTone tone) {
    // 开和关之间 200ms 渐变的是「开的程度」，不是颜色本身：颜色每一帧直接取当时的色调。
    // 用隐式动画去追颜色的话，连接、断开、换明暗时色调自己在渐变，开关会落在后面
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value ? 1 : 0),
      duration: Motion.fade,
      builder: (context, t, child) => Container(
        width: 44,
        height: 26,
        // 描边 2 也占内边距：1 + 2 = 3，圆钮才是代码写的大小
        padding: EdgeInsets.all(isDesktopPlatform ? 3 : 1),
        // 关闭态：灰色描边加灰色圆钮（对面板不低于 3:1），不靠一层很淡的底色。
        // 鼠标操作的平台和侧栏的连接开关是同一种画法：关着是实心的灰轨道、亮的滑块，没有描边
        decoration: isDesktopPlatform
            ? ShapeDecoration(
                shape: const StadiumBorder(),
                color: Color.lerp(Color.alphaBlend(tone.mut.withValues(alpha: 0.72), tone.page), tone.sel, t),
              )
            : ShapeDecoration(
                shape: StadiumBorder(side: BorderSide(color: Color.lerp(tone.mut, tone.sel, t)!, width: 2)),
                color: Color.lerp(tone.sel.withValues(alpha: 0), tone.sel, t),
              ),
        child: AnimatedAlign(
          duration: Motion.fade,
          curve: Motion.slide,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          // 圆钮的位置占 20；关闭时圆钮本身缩到 14，在这个位置里居中
          child: SizedBox.square(
            dimension: 20,
            child: Center(
              child: AnimatedContainer(
                duration: Motion.fade,
                width: value || isDesktopPlatform ? 20 : 14,
                height: value || isDesktopPlatform ? 20 : 14,
                child: Container(
                  key: const ValueKey('cs-switch-thumb'),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.lerp(isDesktopPlatform ? tone.page : tone.mut, tone.onSel, t),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 关掉 [context] 所在的这一页（不是最上面那一个路由）。
///
/// 异步的事做完以后关页用它：等结果的时候上面可能盖了别的（面板、对话框），
/// `Navigator.pop` 关掉的会是盖在上面的那个，这一页留着。上面有东西时先把它们关掉。
void closeOwnRoute(BuildContext context) {
  final route = ModalRoute.of(context);
  // 这一页已经在退出了（人按了返回，或者上一次保存已经关过它）：不再 pop，否则关掉的是下面那一页
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context);
  if (!route.isCurrent) {
    navigator.popUntil((r) => r == route);
  }
  navigator.pop();
}

/// 一块放选项的面板（节点页的排序和视图、日志的级别）。
///
/// 触控的平台：从底部升起（手指够得着）。鼠标操作的平台：窗口中间的一块小面板，
/// 没有东西从底部滑上来；点外面或按 Esc 关掉。[label] 是这块小面板读给读屏的名字
/// （面板的标题）：给了，读屏进入时播报它。触控的平台用不上。
Future<T?> showPanelSheet<T>(BuildContext context, {required WidgetBuilder builder, String? label}) async {
  if (!isDesktopPlatform) {
    return showModalBottomSheet<T>(
      context: context,
      // 从整屏弹出，不被悬浮底部栏盖住
      useRootNavigator: true,
      isScrollControlled: true,
      builder: builder,
    );
  }
  DesktopDialogRoute.open.value++;
  try {
    return await showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierColor: DesktopDialogRoute.scrim,
      builder: (dialogContext) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              key: const ValueKey('panel-dialog'),
              color: DesktopLook.sheet(AppTone.of(dialogContext), Theme.of(dialogContext).brightness),
              elevation: 12,
              shadowColor: const Color(0x66051A48),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(18)),
                side: DesktopLook.edge(AppTone.of(dialogContext)),
              ),
              clipBehavior: Clip.antiAlias,
              // 对读屏是一个对话框：朗读范围收在里面。有名字时打开就读出名字
              child: Semantics(
                scopesRoute: true,
                namesRoute: label != null,
                label: label,
                explicitChildNodes: true,
                // 面板的内容是按底部面板写的（上面有一条拖动把手，所以自己不留上边距）：这里补上
                child: Padding(padding: const EdgeInsets.only(top: 16), child: builder(dialogContext)),
              ),
            ),
          ),
        ),
      ),
    );
  } finally {
    if (DesktopDialogRoute.open.value > 0) DesktopDialogRoute.open.value--;
  }
}

/// 需要再确认一次的操作（删除等）：从底部升起一个面板，两块并排——「取消」和确认。
/// 确认的那一块是红色（[destructive]）或深蓝。点了确认返回 true。
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = false,
}) async {
  // 鼠标操作的平台：屏幕中间的一块小对话框，两颗正常大小的按钮在右下角。没有东西从底部升起
  if (isDesktopPlatform) {
    DesktopDialogRoute.open.value++;
    try {
      final ok = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        barrierColor: DesktopDialogRoute.scrim,
        builder: (dialogContext) {
          final tone = AppTone.of(dialogContext);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Material(
                key: const ValueKey('confirm-panel'),
                color: DesktopLook.sheet(tone, Theme.of(dialogContext).brightness),
                elevation: 12,
                shadowColor: const Color(0x66051A48),
                shape: RoundedRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(18)),
                  side: DesktopLook.edge(tone),
                ),
                // 对读屏是一个有名字的对话框：打开时读出标题，不是只读到落了焦点的那颗键
                child: Semantics(
                  key: const ValueKey('confirm-route'),
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: title,
                  child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 标题和说明放不下时自己滚动，两颗键留在下面：说明里带着很长的名字、字号很大、
                      // 窗口很矮时不把键挤到窗口外面
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                      Semantics(
                        header: true,
                        child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink)),
                      ),
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(message, style: TextStyle(fontSize: 13, height: 1.5, color: tone.mut)),
                        ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      // 一行放不下（按钮上的词很长、字号很大）时换行，先后不变
                      Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          // 两颗键的先后按平台的习惯（见 primaryActionFirst）
                          ...() {
                            final cancelKey = Capsule(
                            key: const ValueKey('confirm-cancel'),
                            size: CapsuleSize.header,
                            grow: false,
                            color: tone.card,
                            // 危险的确认：回车落在取消上，不会一按就删
                            autofocus: destructive,
                            onTap: () => Navigator.pop(dialogContext, false),
                            child: CapsuleLabel(
                              cancelLabel ?? MaterialLocalizations.of(dialogContext).cancelButtonLabel,
                              size: CapsuleSize.header,
                              color: tone.ink,
                            ),
                          );
                            final okKey = Capsule(
                            key: const ValueKey('confirm-ok'),
                            size: CapsuleSize.header,
                            grow: false,
                            autofocus: !destructive,
                            color: destructive ? tone.bad : tone.sel,
                            onTap: () => Navigator.pop(dialogContext, true),
                            child: CapsuleLabel(
                              confirmLabel,
                              size: CapsuleSize.header,
                              color: destructive ? tone.page : tone.onSel,
                            ),
                          );
                            return primaryActionFirst ? [okKey, cancelKey] : [cancelKey, okKey];
                          }(),
                        ],
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          );
        },
      );
      return ok ?? false;
    } finally {
      if (DesktopDialogRoute.open.value > 0) DesktopDialogRoute.open.value--;
    }
  }
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      const inner = Radius.circular(Tiles.inner);
      const outer = Radius.circular(Tiles.outer);
      Widget button(String label, bool value, Color bg, Color fg, BorderRadius radius, Key key) => Expanded(
        child: Tile(
          key: key,
          radius: radius,
          color: bg,
          solid: true,
          padding: EdgeInsets.zero,
          onTap: () => Navigator.pop(sheetContext, value),
          // FitLabel：汉字上提到色块正中，长词放不下时缩小（和其它色块里的词同一套）
          child: Center(
            child: FitLabel(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg)),
          ),
        ),
      );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题和说明放不下时自己滚动，两颗键留在下面：名字很长、字号很大、横屏时
              // 不把键挤出面板
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                          ),
                        ),
                      ),
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
                          child: Text(message, style: TextStyle(fontSize: 12, height: 1.5, color: tone.mut)),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  button(
                    cancelLabel ?? MaterialLocalizations.of(sheetContext).cancelButtonLabel,
                    false,
                    tone.card,
                    tone.ink,
                    const BorderRadius.horizontal(left: outer, right: inner),
                    const ValueKey('confirm-cancel'),
                  ),
                  const SizedBox(width: Tiles.gap),
                  button(
                    confirmLabel,
                    true,
                    destructive ? tone.bad : tone.sel,
                    destructive ? tone.page : tone.onSel,
                    const BorderRadius.horizontal(left: inner, right: outer),
                    const ValueKey('confirm-ok'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return ok ?? false;
}

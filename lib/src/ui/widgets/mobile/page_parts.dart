import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 触控的平台上系统字号调到了 1.2 倍以上：平时一行的几处读数改成两行，写全、不缩小。
/// 鼠标操作的平台窗口宽，各页另有自己的排法，不算。
bool largeTextOf(BuildContext context) => !isDesktopPlatform && MediaQuery.textScalerOf(context).scale(10) > 12;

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
            // 鼠标操作的平台：和下面的表格、说明的字在一条竖线上
            SizedBox(width: (isDesktopPlatform ? DesktopLook.textIndent : 2) + edgeInset),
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
                // 读屏报「标题」，可以按标题在页面之间跳。包在 CjkLift 外面：它要直接拿到 Text 才量得出行框
                return Semantics(
                  header: true,
                  child: CjkLift(
                    text: title,
                    fontSize: style.fontSize!,
                    child: Text(title, maxLines: lines, overflow: TextOverflow.ellipsis, style: style),
                  ),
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
/// 正好落在页面内容的边上；别的（带字的胶囊、鼠标操作的平台上看得见和可点一样大的圆）
/// 缩进 [PageTitle.edgeInset]，同样对齐。
Widget _atEdge(Widget item, {required bool left}) => item is RoundIconButton && item.size == 38 && !isDesktopPlatform
    ? item
    : Padding(
        padding: EdgeInsets.only(left: left ? PageTitle.edgeInset : 0, right: left ? 0 : PageTitle.edgeInset),
        child: item,
      );

/// 圆形图标按钮：看得见的圆是 38，可点的范围至少 48。鼠标操作的平台上圆和别的按钮一样高
/// （[PointerDensity.control]），里面的图标 20。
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
    // 鼠标操作的平台：平常的一颗（38）和按钮一样高；另外指定了小尺寸的小 8（最小 24）
    final size = !isDesktopPlatform || this.size <= 24
        ? this.size
        : this.size == 38
        ? PointerDensity.control
        : (this.size - 8 < 24 ? 24.0 : this.size - 8);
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
                // 鼠标操作的平台：画在内容面上，深色下面板色和内容面分不开，用内容面上的填充色
                color: color ?? (primary ? tone.sel : (isDesktopPlatform ? DesktopLook.fill(tone) : tone.card)),
              ),
              child:
                  child ??
                  Icon(
                    icon,
                    size: isDesktopPlatform && this.size == 38 ? 20 : size * 0.53,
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

/// 空状态上面的那只小猫：和主页第一次打开时是同一个标志，小一号、灰色。
/// 几页的空状态都是这个样子开头。只是装饰，读屏不读。
class EmptyMark extends StatelessWidget {
  const EmptyMark({super.key});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/images/logo.svg',
    width: 40,
    height: 40,
    colorFilter: ColorFilter.mode(AppTone.of(context).mut, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}

/// 鼠标操作的平台上没连着的主页、各页还没有订阅时中间的标志：闭着眼的猫，淡一半（和托盘图标同一个意思：睁眼是已连接）。
class AsleepLogo extends StatelessWidget {
  const AsleepLogo({super.key});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/images/logo-asleep.svg',
        width: 72,
        height: 72,
        colorFilter: ColorFilter.mode(AppTone.of(context).sel.withValues(alpha: .5), BlendMode.srcIn),
        excludeFromSemantics: true,
      );
}

/// 鼠标操作的平台上的空状态：小猫、一句标题、一句说明、一颗带字的实心按钮，四样居中。
///
/// 主页、节点页和订阅页在还没有订阅时都用它：同一个动作在三页上是同一种东西。放不下时自己滚动。
class EmptyAction extends StatelessWidget {
  const EmptyAction({
    super.key,
    required this.title,
    this.tip,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
    this.bottomInset = 40,
    this.shortcut,
  });

  final String title;
  final String? tip;
  final Key actionKey;
  final String actionLabel;
  final VoidCallback onAction;

  /// 下面留多少：内容看起来在页面中间偏上一点。
  final double bottomInset;

  /// 按钮下面一行小字写的快捷键（「快捷键 Ctrl+N」）。不给就不写。
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final tip = this.tip;
    if (isDesktopPlatform) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(32, 24, 32, 24 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AsleepLogo(),
              const SizedBox(height: 28),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: tone.ink),
              ),
              if (tip != null) ...[
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    tip,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: tone.mut, height: 1.5),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              IdleActionButton(key: actionKey, label: actionLabel, onTap: onAction),
              if (shortcut != null) ...[
                const SizedBox(height: 12),
                Text(shortcut!, style: TextStyle(fontSize: 11, color: tone.mut)),
              ],
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, bottomInset),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyMark(),
            const SizedBox(height: 16),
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
/// [headers]：从这一项起是新的一组，上面写组名；[notes]：跟在名字后面的一句说明。
Future<(T,)?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  required T selected,
  Map<T, String> headers = const {},
  Map<T, String> notes = const {},
  BuildContext? anchor,
}) async {
  // 鼠标操作的平台、知道是哪一行点的：在那一行右边原地出下拉菜单，不从底部弹面板
  if (isDesktopPlatform && anchor != null) {
    (T,)? picked;
    await showMenuBelow(anchor, [
      for (final (value, label) in options)
        ContextMenuItem(
          label: label,
          note: notes[value],
          header: headers[value],
          checked: value == selected,
          onSelected: () => picked = (value,),
        ),
    ], alignEnd: true);
    return picked;
  }
  if (!context.mounted) return null;
  // 有组名的一项开始新的一组
  final groups = <List<(T, String)>>[];
  for (final option in options) {
    if (groups.isEmpty || headers.containsKey(option.$1)) groups.add([]);
    groups.last.add(option);
  }
  return showTouchSheet<(T,)>(
    context,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, group) in groups.indexed) ...[
                        if (headers[group.first.$1] case final header?)
                          Padding(
                            padding: EdgeInsets.fromLTRB(6, i == 0 ? 0 : 14, 6, 6),
                            child: Semantics(
                              header: true,
                              child: Text(
                                header,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.mut),
                              ),
                            ),
                          ),
                        TileColumn(
                          children: [
                            for (final (value, label) in group)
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
                                        // 名字在左、说明在右；一行放不下时说明换到下一行
                                        child: Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          spacing: 12,
                                          children: [
                                            Text(
                                              label,
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: on ? tone.onSel : tone.ink,
                                              ),
                                            ),
                                            if (notes[value] case final note?)
                                              Text(note, style: TextStyle(fontSize: 12, color: on ? tone.onSel : tone.mut)),
                                          ],
                                        ),
                                      ),
                                      if (on) const SizedBox(width: 6),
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
                      ],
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

/// 开关：轨道 44×26，圆钮 20。开是深蓝轨道，关是灰轨道；圆钮滑过去。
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
      child: _track(tone, MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade),
    );
  }

  Widget _track(AppTone tone, Duration duration) {
    // 开和关之间渐变的是「开的程度」，不是颜色本身：颜色每一帧直接取当时的色调。
    // 用隐式动画去追颜色的话，连接、断开、换明暗时色调自己在渐变，开关会落在后面
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value ? 1 : 0),
      duration: duration,
      builder: (context, t, child) => Container(
        // 鼠标操作的平台和侧栏的连接开关一样大
        width: isDesktopPlatform ? DesktopLook.toggle.width : 44,
        height: isDesktopPlatform ? DesktopLook.toggle.height : 26,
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
          duration: duration,
          curve: Motion.slide,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          // 圆钮的位置占 20；关闭时圆钮本身缩到 14，在这个位置里居中
          child: SizedBox.square(
            dimension: 20,
            child: Center(
              child: AnimatedContainer(
                duration: duration,
                width: value || isDesktopPlatform ? 20 : 14,
                height: value || isDesktopPlatform ? 20 : 14,
                child: Container(
                  key: const ValueKey('cs-switch-thumb'),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // 鼠标操作的平台：关着时是亮的圆钮，深色下也是，和侧栏的连接开关一个样子
                    color: Color.lerp(isDesktopPlatform ? const Color(0xFFFFFFFF) : tone.mut, tone.onSel, t),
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

/// 关掉 [context] 所在的这一页（不是最上面那一个路由）。关掉了，或者它已经在退出，返回 true。
///
/// 异步的事做完以后关页用它：等结果的时候上面可能盖了别的（面板、对话框），
/// `Navigator.pop` 关掉的会是盖在上面的那个，这一页留着。上面有这一页的面板、对话框时先把它们关掉。
/// 上面盖的是另一页（例如等结果时一键导入打开的添加页）时什么都不关，返回 false：那一页和它弹出的
/// 东西是别的事，不能连带关掉；这一页留着，由调用方等它回到最上面再关（[CloseOwnRouteWhenShown]）。
/// 「什么都不关」只对路由表里的页（有 [Page] 的路由，例如 GoRouter 的页面）成立：这一页没有 [Page] 时
/// 看不出上面哪些是另一页弹出的，从最上面关到这一页或者最近的整页为止，停在整页上时返回 false。
bool closeOwnRoute(BuildContext context) {
  final route = ModalRoute.of(context);
  // 这一页已经在退出了（人按了返回，或者上一次保存已经关过它）：不再 pop，否则关掉的是下面那一页
  if (route == null || !route.isActive) return true;
  if (route.settings case final Page<Object?> own when _routerHasNewerPage(context, own)) return false;
  final navigator = Navigator.of(context);
  if (!route.isCurrent) {
    // 路由表里的页（GoRouter 的页面）：这一页后面还有页，就是盖着另一页。没有页的面板、对话框
    // 跟着它下面的那一页，后面没有页时上面只有这一页自己弹出的东西
    final pages = navigator.widget.pages;
    final own = route.settings;
    if (own is Page<Object?>) {
      final index = pages.indexOf(own);
      if (index >= 0 && index < pages.length - 1) return false;
      navigator.popUntil((r) => r == route);
    } else {
      navigator.popUntil((r) => r == route || r is PageRoute);
      if (!route.isCurrent) return false;
    }
  }
  navigator.pop();
  return true;
}

/// [own] 在 GoRouter 的路由表里，但不是最上面那一页：另一页已经打开（例如一键导入），导航还没重建，
/// [Navigator.pages] 里还看不到它。这时 pop 这一页，GoRouter 会把路由表里排在它后面的页一起删掉。
bool _routerHasNewerPage(BuildContext context, Page<Object?> own) {
  final key = own.key;
  if (key == null) return false;
  final routes = GoRouter.maybeOf(context)?.routerDelegate.currentConfiguration;
  final top = routes?.lastOrNull;
  if (routes == null || top == null || top.pageKey == key) return false;
  bool contains(List<RouteMatchBase> matches) =>
      matches.any((m) => m.pageKey == key || (m is ShellRouteMatch && contains(m.matches)));
  return contains(routes.matches);
}

/// 异步的事做完以后关掉这一页：上面盖着另一页时（[closeOwnRoute] 返回 false），
/// 等那一页关掉、这一页回到最上面再关。
mixin CloseOwnRouteWhenShown<T extends StatefulWidget> on State<T> {
  bool _closing = false;
  bool _closeWhenShown = false;
  VoidCallback? _onClosed;

  /// 等着关页时监听的 GoRouter 路由表（见 [_retryAfterFrame]）。
  Listenable? _routes;

  /// 已经要求关掉这一页（[closeOwnRouteWhenShown]），还没关掉。这期间页面不该再提交一次，
  /// 也不该放行返回：关页要等一帧，盖着另一页时要等更久，页面上的按钮这时还点得到。
  /// 变成 true 时页面会重建一次。
  bool get closingOwnRoute => _closing;

  /// 这一帧画完后关掉这一页，关掉以后（或它已经在退出）调用 [onClosed]。上面盖着另一页时先不关，
  /// 等回到最上面再关、再调用；这一页在那之前被移除就不调用。
  ///
  /// 不在这一帧里关：别的页可能刚打开（例如一键导入），已经进了 GoRouter 的路由表、导航还没重建，
  /// 这时看不出上面有页；pop 这一页时 GoRouter 会把路由表里排在它后面的页一起删掉。
  void closeOwnRouteWhenShown({VoidCallback? onClosed}) {
    if (!_closing) {
      _closing = true;
      if (mounted) setState(() {});
    }
    _stopWaiting();
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted) return;
      if (closeOwnRoute(context)) {
        onClosed?.call();
        return;
      }
      _closeWhenShown = true;
      _onClosed = onClosed;
      _routes = GoRouter.maybeOf(context)?.routerDelegate?..addListener(_retryAfterFrame);
    });
    binding.ensureVisualUpdate();
  }

  /// 等着关页时再试一次：这一页回到了最上面（依赖变化），或者 GoRouter 的路由表变了（排在后面、
  /// 还没进导航就被移除的页不会让依赖变化）。在帧尾、导航按新的路由表重建以后试；看这一页是不是
  /// 最上面和关页在同一个回调里，不在最上面（例如自己开着对话框）就接着等，不替用户关掉对话框。
  void _retryAfterFrame() {
    if (!_closeWhenShown) return;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!_closeWhenShown || !mounted || !(ModalRoute.isCurrentOf(context) ?? false)) return;
      if (!closeOwnRoute(context)) return;
      _closeWhenShown = false;
      final onClosed = _onClosed;
      _onClosed = null;
      _stopWaiting();
      onClosed?.call();
    });
    binding.ensureVisualUpdate();
  }

  void _stopWaiting() {
    _routes?.removeListener(_retryAfterFrame);
    _routes = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 依赖这一页是不是最上面：盖着的那一页、对话框关掉时这里会再跑一次
    _retryAfterFrame();
  }

  @override
  void dispose() {
    _stopWaiting();
    super.dispose();
  }
}

/// 触控的平台从底部升起的面板。从整屏弹出：页面自己的导航器在悬浮底部栏后面，面板会被它盖住。
Future<T?> showTouchSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = false,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  builder: (_) => SheetTone(child: Builder(builder: builder)),
);

/// 里面的内容用弹层的那一组色调（见 [AppTone.sheet]）。底色由主题给。
class SheetTone extends StatelessWidget {
  const SheetTone({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context).sheet(theme.brightness);
    return Theme(
      data: theme.copyWith(
        // 没有指定颜色的拼块取的是主题里的这一项
        colorScheme: theme.colorScheme.copyWith(surfaceContainerLow: tone.card),
        extensions: [...theme.extensions.values.where((e) => e is! AppTone), tone],
      ),
      child: child,
    );
  }
}

/// 一块放选项的面板（节点页的排序和视图、日志的级别）。
///
/// 触控的平台：从底部升起（手指够得着）。鼠标操作的平台：窗口中间的一块小面板，
/// 没有东西从底部滑上来；点外面或按 Esc 关掉。[label] 是这块小面板读给读屏的名字
/// （面板的标题）：给了，读屏进入时播报它。触控的平台用不上。
Future<T?> showPanelSheet<T>(BuildContext context, {required WidgetBuilder builder, String? label}) async {
  if (!isDesktopPlatform) {
    return showTouchSheet<T>(context, builder: builder);
  }
  return showDesktopDialog<T>(
    context,
    builder: (dialogContext) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Material(
            key: const ValueKey('panel-dialog'),
            color: DesktopLook.sheet(AppTone.of(dialogContext), Theme.of(dialogContext).brightness),
            elevation: 12,
            shadowColor: AppTone.of(dialogContext).shadow.withValues(alpha: 0.4),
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
              child: Padding(padding: const EdgeInsets.only(top: DesktopLook.dialogInset), child: builder(dialogContext)),
            ),
          ),
        ),
      ),
    ),
  );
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
    final ok = await showDesktopDialog<bool>(
      context,
      builder: (dialogContext) => DesktopPanel(
        name: 'confirm',
        title: title,
        message: message,
        actions: [
          DesktopPanelButton(
            key: const ValueKey('confirm-cancel'),
            label: cancelLabel ?? MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            // 危险的确认：回车落在取消上，不会一按就删
            autofocus: destructive,
            onTap: () => Navigator.pop(dialogContext, false),
          ),
          DesktopPanelButton(
            key: const ValueKey('confirm-ok'),
            label: confirmLabel,
            primary: true,
            destructive: destructive,
            autofocus: !destructive,
            onTap: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
  // 红块上的字用页面的底色，不用面板的（深色主题里面板是蓝的）
  final onBad = AppTone.of(context).page;
  final ok = await showTouchSheet<bool>(
    context,
    isScrollControlled: false,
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
                    destructive ? onBad : tone.onSel,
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

/// 鼠标操作的平台上一页中间的大按钮：深蓝的胶囊。没连接的主页写「连接」或「重试」（失败时旁边
/// 「看日志」是安静的一颗），连接中换成安静的「取消」，正在断开时里面转一圈、不接点击；
/// 没有订阅时的主页、订阅页和节点页写「添加订阅」。
class IdleActionButton extends StatelessWidget {
  const IdleActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.spokenLabel,
    this.quiet = false,
    this.focusNode,
  });

  /// 外面要把焦点放过来时给。
  final FocusNode? focusNode;

  final String label;

  /// 读屏名称和看得见的字不同时给（「取消」读作「取消连接」）。
  final String? spokenLabel;

  /// 正在断开：转一圈，不能点。
  final bool busy;

  /// 连接中的「取消」、失败时的「看日志」：不是这一页的主动作，画成安静的一颗（填充色的底、正文色的字）。
  final bool quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final ink = quiet ? tone.ink : tone.onSel;
    final text = Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink));
    return Semantics(
      button: true,
      enabled: !busy,
      label: spokenLabel ?? label,
      // 读屏的点按：里面那一层的点按和文字都不报，动作挂在这里。键盘焦点的标志由里面那一层给出
      onTap: busy ? null : onTap,
      // 键盘焦点：深蓝的框画在按钮外面、隔开一圈（画在深蓝的底上看不见）
      child: FocusOutline(
        radius: const BorderRadius.all(Radius.circular(999)),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Material(
            color: quiet ? DesktopLook.fill(tone) : tone.sel,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: busy ? null : onTap,
              focusNode: focusNode,
              excludeFromSemantics: true,
              // 只在鼠标操作的平台出现
              child: Container(
                constraints: const BoxConstraints(minWidth: 148),
                height: PointerDensity.primary,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Center(
                    widthFactor: 1,
                    child: ExcludeSemantics(
                      child: busy
                          ? SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: tone.onSel),
                            )
                          : text,
                    ),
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

import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// 节点列表里的一块。
///
/// 单列：左边是节点名（按「|」拆成主行和副行），右边是延迟；延迟占固定宽度，
/// 名字再长也只在左边折。双列（[compact]）：第一行名字，第二行名字的其余部分（或落点）和延迟。选中的一块是深蓝（鼠标操作的平台的单列里是面板色的底加深蓝粗体的名字）。
class ProxyTile extends StatelessWidget {
  const ProxyTile({
    super.key,
    required this.name,
    required this.delay,
    required this.tested,
    required this.radius,
    this.selected = false,
    this.compact = false,
    this.via,
    this.showSuffix = false,
    this.dense = false,
    this.type,
    this.isGroup = false,
    this.landing,
    this.menuOpen = false,
    this.onOpen,
    this.openLabel,
    this.reserveOpen = false,
    this.inert = false,
    this.inUse = false,
    this.willUse = false,
    this.onTap,
    this.customSemanticsActions,
  });

  /// 读屏的自定义操作（右键菜单的那几项）：挂在这一行自己的节点上。
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;

  /// 现在的流量实际走的是这个节点，但选中的不是它（选中的是一个组，组落到了它）。
  final bool inUse;

  /// 没连接：连上以后会用这个节点（上次用的那一个，主页写的「连接后使用」）。
  final bool willUse;

  /// 按鼠标的尺寸排：一行（单列高 36，多列高 34），没选中时平时没有底色、鼠标移上去才有。
  final bool dense;

  /// 节点的类型（协议名）；嵌套的代理组写「自动选择」「手动选择」。只在 [dense] 的单列里写，
  /// 占固定的一列。
  final String? type;

  /// 这一项是一个嵌套的代理组，不是节点：名字前面有一个小方块标记。只在 [dense] 的单列里画。
  final bool isGroup;

  /// [isGroup] 的一项现在用的是哪个节点：[dense] 里写在类型那一栏（「→ 日本 01」）。不知道时是 null，那一栏空着。
  final String? landing;

  /// 这一行的右键菜单开着：一直是鼠标停着的底色，看得出菜单是对哪一行的。
  final bool menuOpen;

  /// 行尾的「›」：去看这个组里面有什么（点行本身是「让这一组走它」）。没有就不画。
  final VoidCallback? onOpen;

  /// 这个组名给读屏用：「›」的名称。
  final String? openLabel;

  /// 行尾给「›」留不留地方。同一张表里有的行有、有的行没有时都留，每一行的延迟才对得齐。
  final bool reserveOpen;

  /// 这一行不能选（自动选节点的组里的）：鼠标移上去不变色。它仍能聚焦、能点——点了由页面
  /// 提示为什么不能选。
  final bool inert;

  /// 行尾那个位置多宽。列头用同一个数。
  /// 「›」可点的范围宽 36、离行边 2，行自己的留白是 10：留 28，延迟那一列正好让开它。
  static const double openWidth = 28;

  final String name;

  /// 延迟（毫秒）。
  final int delay;

  /// 这个节点有没有测过速。测过但 [delay] 不大于 0 表示测速失败。
  final bool tested;
  final BorderRadius radius;
  final bool selected;

  /// 这一项是分组时，它最后落到的节点名。写成「→ 节点名」。
  final String? via;

  /// 双列视图：两行。第一行名字的主行；第二行左边是主行放不下的字和「|」后面的部分（分组写
  /// 「→ 落到的节点」），右边延迟。
  final bool compact;

  /// [dense] 的多列视图里，同一组有别的节点主行和它一样（「香港 | IEPL」「香港 | 流媒体」）：
  /// 名字后面写「|」后面的部分，分得开。有落点时仍写落点。
  final bool showSuffix;

  /// 点了做什么。分组不能手动选时，页面传进来的是「提示一下为什么不能选」（同时把 [inert] 设为真）。
  final VoidCallback? onTap;

  /// 单列时延迟数字那一格多宽、它和信号格之间隔多少。列头用同一组数。
  static const double latencyWidth = 50;

  /// 类型一栏多宽。[row] 是一行里面（不含左右的留白）多宽，[scale] 是系统字号放大几倍。列头用同一个数。
  static double typeWidth(double row, double scale) => (96 + DesktopLook.extraColumn(row / scale, 0.25)) * scale;
  static const double signalGap = 6;

  /// [dense] 的一行多高：[base] 是默认字号下的，系统字号调大时跟着长高。
  static double denseHeight(BuildContext context, double base) => deskExtent(context, base);

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final dark = selected;
    // 读屏：名字，落到哪个节点（分组），延迟
    final label = [
      spokenNodeName(name, l10n.a11ySeparator),
      if (via ?? landing case final node?) l10n.a11yVia(node),
      if (inUse) l10n.nodeInUse,
      if (willUse) l10n.willUse,
      spokenLatency(l10n, delay: delay, tested: tested),
    ].join(l10n.a11ySeparator);
    if (dense) {
      final height = compact ? PointerDensity.cell : PointerDensity.row;
      final row = HoverBuilder(
        builder: (context, hovered) => Tile(
          radius: radius,
          semanticLabel: label,
          customSemanticsActions: customSemanticsActions,
          // 选中：品牌的面板色（实心深蓝留给分段选择）；鼠标停着：淡一档
          color: selected
              ? DesktopLook.selectedFill(tone)
              // 不能点的行（自动选节点的组里的）：鼠标移上去不变色
              : menuOpen || (hovered && onTap != null && !inert)
              ? DesktopLook.hover(tone)
              : tone.card.withValues(alpha: 0),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minHeight: denseHeight(context, height),
          selected: selected,
          adapt: false,
          onTap: onTap,
          // 这一行不够宽（窗口窄的时候）时不写类型：名字优先
          // 底是淡的：字不反白。选中的名字是深蓝的粗体
          child: LayoutBuilder(
            builder: (context, box) {
              // 写了宽度的两栏跟着系统字号变宽（列头用同一个算法）：不然数字被缩回去
              final scale = scaledExtent(context, 1);
              final body = _denseBody(context, tone, typeWidth: box.maxWidth >= 420 ? typeWidth(box.maxWidth, scale) : null, scale: scale);
              if (!inUse || selected) return body;
              // 实际在用的节点（选的是一个组、组落到它）：行首的留白里一个小圆点，不占名字的位置，
              // 每一行的名字仍然对齐
              return Stack(
                clipBehavior: Clip.none,
                // 里面那一行拿到的约束和没有这一层时一样：不然它缩到文字的高度，贴在上边
                fit: StackFit.passthrough,
                children: [
                  body,
                  PositionedDirectional(
                    start: -8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Container(
                        key: const ValueKey('proxy-in-use'),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: tone.dot, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
      if (onOpen == null || compact) return row;
      // 行尾的「›」是另一个动作：放在这一行的上面一层，不在行里面。行把自己读成一句话时会把
      // 里面的东西都并进去，放在里面读屏读不到它、键盘也到不了
      return Stack(
        children: [
          row,
          PositionedDirectional(
            end: 2,
            top: 0,
            bottom: 0,
            child: Center(
              child: RoundIconButton(
                key: ValueKey('proxy-open-$name'),
                icon: CsIcons.chevronRight,
                tooltip: openLabel ?? name,
                size: 22,
                color: tone.card.withValues(alpha: 0),
                iconColor: tone.mut,
                onTap: onOpen,
              ),
            ),
          ),
        ],
      );
    }
    // 双列：两行。第一行名字用满块宽，第二行左边是名字的其余部分（分组写落到的节点）、右边是延迟。
    // 延迟和名字排在同一行时，带国旗和编号的真实节点名只剩四五个字，分不出是哪个节点
    return Tile(
      radius: radius,
      semanticLabel: label,
      customSemanticsActions: customSemanticsActions,
      color: dark ? tone.sel : tone.card,
      // 双列的格子高 48：上下留白收一点，两行正好放下，格子不变高。上面多一点：字的上半截本来就空，
      // 一样多的话看起来偏上
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 18,
        compact ? 8.5 : 9,
        compact ? 10 : 14,
        compact ? 6.5 : 10,
      ),
      minHeight: 48,
      selected: selected,
      onTap: onTap,
      child: compact
          ? NodeTileBody(name: name, via: via, delay: delay, tested: tested, selected: selected)
          : _wideBody(tone, dark),
    );
  }

  /// 鼠标的尺寸下的一行：名字（主行，后面跟浅色的副行或落点），类型，延迟。[typeWidth] 是 null 时不写类型。
  Widget _denseBody(BuildContext context, AppTone tone, {required double? typeWidth, required double scale}) {
    // 这一行的底是淡的（选中也是）：字不反白
    final muted = tone.mut;
    final parts = splitNodeName(name);
    final (flag, primary) = splitFlag(parts.primary);
    // 代理组写它现在用的节点，写在类型那一栏；那一栏不显示时（窗口窄）写在名字后面
    final showType = compact ? type != null : typeWidth != null;
    final now = isGroup && landing != null ? '→ ${splitFlag(splitNodeName(landing!).primary).$2}' : null;
    final second = isGroup ? now : type;
    final suffix = compact && !showSuffix ? null : parts.secondary;
    final tail = isGroup
        ? [?suffix, if (!showType) ?now].join('  ')
        : via != null
        ? '→ ${splitNodeName(via!).primary}'
        : suffix;
    // 名字前面的记号（国旗、代理组的方块）占一样宽的一格：后面的名字从同一条线开始。国旗看得见的左边
    // 贴着这一格的左边（和列头、标题的字对齐），方块在国旗的中线上
    final flagSize = MediaQuery.textScalerOf(context).scale(_flagSize);
    Widget lead(Widget mark, double shift) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: SizedBox(
        width: deskExtent(context, 24),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Transform.translate(offset: Offset(shift, 0), child: mark),
        ),
      ),
    );
    final nameLine = _nameWithMark(
      context,
      tone,
      primary: primary,
      tail: tail,
      // 名字后面写着现在用的节点时，提示里也写；写在类型那一栏时那一栏自己有提示
      node: via ?? (isGroup && !showType ? landing : null),
    );
    Widget secondLine(double size) {
      final line = Text(
        second ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: size, color: muted),
      );
      return now == null
          ? line
          : FullTextTip(message: '→ ${displayNodeName(landing!)}', partial: _halfWritten(landing), child: line);
    }

    return Row(
      children: [
        // 嵌套的代理组：名字前面一个小方块，和节点分开。多列的格子里也画：主页的快速切换里组和节点排在一起
        if (isGroup && flag == null)
          lead(
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: tone.sel.withValues(alpha: 0.55),
                borderRadius: const BorderRadius.all(Radius.circular(2)),
              ),
            ),
            (FlagBadge.visibleWidthFor(flagSize) - 7) / 2,
          ),
        // 名字自己带的国旗：比字大一点
        if (flag != null) lead(FlagBadge(flag, fontSize: _flagSize), -FlagBadge.insetFor(flagSize)),
        if (compact) ...[
          Expanded(
            child: showType
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [nameLine, const SizedBox(height: 3), secondLine(11)],
                  )
                : nameLine,
          ),
          const SizedBox(width: 8),
          // 没测过延迟：不画
          if (tested) LatencyText(delay: delay, tested: tested, size: 12, timeoutSize: 12),
        ] else
          Expanded(
            // 名字、类型、延迟的字号不一样：按基线排，信号格的底也在这条线上
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: nameLine),
                if (showType) ...[const SizedBox(width: 12), SizedBox(width: typeWidth, child: secondLine(12))],
                const SizedBox(width: 8),
                // 没测过延迟：这一栏空着（位置照留）。每一行都画三格不亮的信号加「--」，一屏全是不带信息的记号
                if (!tested)
                  SizedBox(width: LatencySignal.width + ProxyTile.signalGap + ProxyTile.latencyWidth * scale)
                else ...[
                  // 三格信号在数字前面。数字那一格宽度定死、靠右：位数不同的行，信号格仍在同一条竖线上
                  _OnBaseline(child: LatencySignal(delay: delay, tested: tested)),
                  const SizedBox(width: ProxyTile.signalGap),
                  SizedBox(
                    width: ProxyTile.latencyWidth * scale,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: LatencyText(delay: delay, tested: tested, size: 12, timeoutSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        // 行尾留给「›」的地方（它画在这一行的上面一层，见 build）
        if (reserveOpen && !compact) const SizedBox(width: openWidth),
      ],
    );
  }

  static const double _flagSize = 17;

  /// 行里写在「→」后面的 [node] 只写了「|」前面那一半。
  static bool _halfWritten(String? node) => node != null && splitNodeName(node).secondary != null;

  /// 名字（后面跟副行或落点）和「正在使用」「连接后使用」标记。名字放不下时先截名字，标记留着；
  /// 名字写不全时鼠标停着的提示里也写上标记，和名字后面写着的节点 [node] 的全名。
  Widget _nameWithMark(
    BuildContext context,
    AppTone tone, {
    required String primary,
    required String? tail,
    required String? node,
  }) {
    final l10n = S.of(context);
    final mark = [if (inUse) l10n.nodeInUse, if (willUse) l10n.willUse];
    // 行高钉死：名字里有国旗、汉字时这一行是几种字体拼的，不钉会高出一个像素
    const strut = StrutStyle(fontSize: 13, height: 1.3, forceStrutHeight: true);
    final nameText = Text.rich(
      TextSpan(
        text: primary,
        children: [
          if (tail != null && tail.isNotEmpty)
            TextSpan(
              text: '  $tail',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: tone.mut),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      strutStyle: strut,
      style: TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: selected ? FontWeight.w700 : AppType.medium,
        color: selected ? tone.sel : tone.ink,
      ),
    );
    final full = node == null ? displayNodeName(name) : '${displayNodeName(name)} → ${displayNodeName(node)}';
    final partial = _halfWritten(node);
    if (mark.isEmpty) return FullTextTip(message: full, partial: partial, child: nameText);
    return FullTextTip(
      message: [full, ...mark].join('  '),
      partial: partial,
      // 实际在用的那一行：行首的圆点之外，字里也写出来。没连接时上次用的那一行：和主页的「连接后使用」对上
      child: LayoutBuilder(
        builder: (context, box) {
          final markText = '  ${mark.join('  ')}';
          final markStyle = TextStyle(fontSize: 11, height: 1.3, fontWeight: FontWeight.w600, color: tone.mut);
          // 标记一般整段留着、先截名字；字号放大、列表又窄，连标记都放不下时，标记也跟着截，不溢出
          final markWidth = textLineWidth(context, markText, markStyle);
          final markWidget = Text(
            markText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            strutStyle: strut,
            style: markStyle,
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(child: nameText),
              if (markWidth <= box.maxWidth) markWidget else Flexible(child: markWidget),
            ],
          );
        },
      ),
    );
  }

  Widget _wideBody(AppTone tone, bool dark) {
    return Row(
      children: [
        Expanded(
          child: NodeLabel(
            // 副行写「→ 落到的节点」
            name: name,
            secondary: via == null ? null : '→ $via',
            fontSize: 13,
            weight: selected ? FontWeight.w700 : AppType.medium,
            color: dark ? tone.onSel : tone.ink,
            mutedColor: dark ? tone.onSel.withValues(alpha: 0.78) : tone.mut,
          ),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 46),
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: LatencyText(
              delay: delay,
              tested: tested,
              size: 16,
              onSel: dark,
            ),
          ),
        ),
      ],
    );
  }
}

/// 双列的一格里的字：第一行名字，第二行左边是第一行放不下的字和「|」后面的部分（分组写「→ 落到的
/// 节点」），右边延迟。节点页的双列和主页展开的节点列表用同一个。
class NodeTileBody extends StatelessWidget {
  const NodeTileBody({
    super.key,
    required this.name,
    required this.delay,
    required this.tested,
    required this.selected,
    this.via,
  });

  final String name;

  /// 这一项是分组时，它最后落到的节点名。
  final String? via;
  final int delay;
  final bool tested;

  /// 压在选中的深蓝上。
  final bool selected;

  /// 双列的第二行：字的基线离这一行上边多远。
  static const double _tailBaseline = 12.5;

  // 双列的两行各写什么，和延迟占多宽
  static final Map<(String, String?, double, TextScaler, bool, String), (String, String, double)> _compactLines = {};

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final dark = selected;
    final muted = dark ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    final nameStyle = TextStyle(fontSize: 13, fontWeight: AppType.medium, height: 1.3);
    // 系统开了粗体时 Text 会自己加粗：量的时候也按粗体
    final tailStyle = TextStyle(
      fontSize: 11,
      color: muted,
      height: 1.35,
      // 字重写明：主页展开的那一组给的默认字重是粗的
      fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : FontWeight.w400,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final timeout = S.of(context).latencyTimeout;
    return LayoutBuilder(
      builder: (context, box) {
        // 要排好几次版才知道怎么写：同一个名字、同样的宽度只量一次。连接、断开时颜色渐变，
        // 每一帧都会重建所有的格子
        if (_compactLines.length > 500) _compactLines.clear();
        final (first, second, latencyWidth) = _compactLines.putIfAbsent(
          (name, via, box.maxWidth, scaler, MediaQuery.boldTextOf(context), timeout),
          () {
            final parts = splitNodeName(name);
            if (via != null) return (parts.primary, '→ ${splitNodeName(via!).primary}', 0);
            // 延迟至少占「1234 ms」和「超时」里较宽的那么宽：没测过、测完、超时，左边的字都不变
            final latencyWidth = math.max(
              scaler.scale(43),
              textLineWidth(context, timeout, const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            );
            // 没有落点时，第一行放不下的字接到第二行。按选中时的粗体量：选中前后在同一个地方换行
            final width = box.maxWidth - 6 - latencyWidth;
            String tail(String rest) => [if (rest.isNotEmpty) rest, ?parts.secondary].join(' · ');
            final (first, rest) = _breakLine(
              context,
              parts.primary,
              nameStyle.copyWith(fontWeight: FontWeight.w700),
              box.maxWidth,
              restFits: (rest) => textLineWidth(context, tail(rest), tailStyle) <= width,
            );
            // 倍率常写在名字最后：放不下时省略前面，留住末尾
            return (first, _keepEnd(context, tail(rest), tailStyle, width), latencyWidth);
          },
        );
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // 行高钉死：名字里有国旗、汉字时，这一行是几种字体拼的，各自的上下比例不一样，
              // 不钉的话行会高出一个像素，把下面那一行顶出格子
              strutStyle: const StrutStyle(fontSize: 13, height: 1.3, forceStrutHeight: true),
              style: nameStyle.copyWith(
                fontWeight: selected ? FontWeight.w700 : null,
                color: dark ? tone.onSel : tone.ink,
              ),
            ),
            // 第二行的高度和基线都固定（跟着系统字号放大）：延迟写成数字、「超时」还是「--」，行高不一样，
            // 两边的字都在同一条线上
            SizedBox(
              height: scaler.scale(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: second.isEmpty
                        ? const SizedBox.shrink()
                        : Baseline(
                            baseline: scaler.scale(_tailBaseline),
                            baselineType: TextBaseline.alphabetic,
                            child: Text(second, maxLines: 1, overflow: TextOverflow.ellipsis, style: tailStyle),
                          ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: math.min(latencyWidth, box.maxWidth - 6),
                      maxWidth: box.maxWidth - 6,
                    ),
                    // 字号放得很大、格子又窄时，延迟缩小到放得下，不撑破这一格。只看宽度：
                    // 文字的框比这一行高一点，按高度算的话平时也会缩
                    child: OverflowBox(
                      alignment: Alignment.topRight,
                      maxHeight: double.infinity,
                      fit: OverflowBoxFit.deferToChild,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topRight,
                        child: Baseline(
                          baseline: scaler.scale(_tailBaseline),
                          baselineType: TextBaseline.alphabetic,
                          child: LatencyText(
                            delay: delay,
                            tested: tested,
                            size: 11,
                            timeoutSize: 11,
                            onSel: dark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// [text] 在 [width] 里排成的第一行，和放不下的其余部分。[restFits]：其余部分第二行放不放得下。
///
/// 依次试：在空格处断开；在排版器自己换行的地方断开（汉字之间、连字符后面）；放满一行再断开
/// （会把词拆成两半）。前两处要第一行过半、第二行放得下才用。都写不全时用排版器换行的地方，
/// 那样第一行会空出一半以上（例如国旗后面是一个长词）才放满一行。
(String, String) _breakLine(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  required bool Function(String rest) restFits,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width);
  final boundary = painter.getLineBoundary(const TextPosition(offset: 0)).end;
  painter.dispose();
  if (boundary >= text.length) return (text, '');
  // 不从数字中间断开：「0.5x」断成「0.」和「5x」，会看成 5 倍
  int beforeNumber(int end) {
    final head = text.substring(0, end);
    if (!text.substring(end).startsWith(RegExp(r'[\d.xX×倍]'))) return end;
    final start = head.length - RegExp(r'[\d.]*$').stringMatch(head)!.length;
    return start > 0 ? start : end;
  }

  final natural = beforeNumber(boundary);
  // 按宽度算，不按下标：一面国旗占四个码元，汉字比字母宽
  bool halfFull(int end) => textLineWidth(context, text.substring(0, end).trimRight(), style) >= width / 2;
  (String, String) split(int end) => (text.substring(0, end).trimRight(), text.substring(end).trimLeft());

  final space = text[natural] == ' ' ? natural : text.substring(0, natural).lastIndexOf(' ');
  for (final end in [if (space > 0) space, natural]) {
    if (halfFull(end) && restFits(split(end).$2)) return split(end);
  }
  final chars = text.characters;
  var low = 1, high = chars.length;
  while (low < high) {
    final middle = (low + high + 1) ~/ 2;
    if (textLineWidth(context, chars.take(middle).string, style) <= width) {
      low = middle;
    } else {
      high = middle - 1;
    }
  }
  final full = split(beforeNumber(chars.take(low).string.length));
  return restFits(full.$2) || !halfFull(natural) ? full : split(natural);
}

/// [text] 在 [width] 里放不下时，从前面省略：「…」加上放得下的末尾，尽量从一个词的开头写起：
/// 末尾正好从词首开始时整段留着，从词中间开始时跳到下一个词。
String _keepEnd(BuildContext context, String text, TextStyle style, double width) {
  if (textLineWidth(context, text, style) <= width) return text;
  final chars = text.characters;
  var low = 1, high = chars.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (textLineWidth(context, '…${chars.skip(middle)}', style) <= width) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  // 不从数字中间写起：「0.5倍」写成「…5倍」，会看成 5 倍。跳过这个数字剩下的部分和紧跟的倍率单位
  if (RegExp(r'^[\d.]$').hasMatch(chars.elementAt(low - 1))) {
    low += RegExp(r'^[\d.]*[xX×倍]?').stringMatch(chars.skip(low).string)!.length;
  }
  final end = chars.skip(low).toString();
  final space = end.indexOf(' ');
  final words = chars.elementAt(low - 1) == ' ' || space < 0 || space > end.length ~/ 3 ? end : end.substring(space);
  return '…${words.replaceFirst(RegExp('^[ ·]+'), '')}';
}

/// 排在按基线对齐的一行里时，底边坐在基线上（不是文字的部件自己没有基线）。
class _OnBaseline extends SingleChildRenderObjectWidget {
  const _OnBaseline({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOnBaseline();
}

class _RenderOnBaseline extends RenderProxyBox {
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => size.height;

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => getDryLayout(constraints).height;
}

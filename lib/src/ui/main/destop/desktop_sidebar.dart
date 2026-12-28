import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/frame_front.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart' show LastInput;
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏：品牌、导航项、底部的状态词和电源键（鼠标操作的平台上是连接开关）。
///
/// 和手机的悬浮底部栏是同一件东西换了个形状：导航项是一列拼块，选中的是深蓝（鼠标操作的平台上
/// 画在窗口外框上：连着是亮一档的深蓝，没连着是一块亮一些的底），换页时那一块滑过去；电源键只有这一颗，在侧栏里，所以停在哪一页都能连、能断。
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.index,
    required this.onDestination,
    required this.phase,
    required this.hasSubscription,
    required this.onPower,
    this.onLogs,
    this.logsSelected = false,
    this.status,
    this.direct = false,
    this.dense,
    this.rail = false,
  });

  /// 只剩图标的窄侧栏。鼠标操作的平台上窗口窄的时候：名称放进悬停提示，底部只留连接开关。
  /// 触控的平台上屏幕矮的时候（横放的手机）：不画标志，地方给导航项；底部是状态词和电源键，长按图标看名称。
  final bool rail;

  /// 按鼠标的尺寸排（导航项矮一些，没选中的平时没有底色）。默认跟着平台：电脑上是，
  /// 走这个框架的平板不是。
  final bool? dense;

  /// 现在在第几页（主页、节点、订阅、附加规则、设置）。
  final int index;
  final ValueChanged<int> onDestination;
  final ConnectionPhase phase;

  /// 没有订阅时电源键变淡，点了去添加订阅。
  final bool hasSubscription;
  final VoidCallback onPower;

  /// 打开日志。日志是排查问题时反复要看的东西，桌面上是和另外五项并排的一页，
  /// 不埋在设置里。不给就没有这一项。
  final VoidCallback? onLogs;

  /// 现在看的是日志（这时 [index] 指的那一页被它盖着，不标为选中）。
  final bool logsSelected;

  /// 电源键那一条上面的读数：当前节点、出站模式、网速，或者上一次为什么没连上。
  /// 每一页都看得到，不用回主页。
  final Widget? status;

  /// 连着、出站模式是直连：流量不走代理，状态词写「直连中」。
  final bool direct;

  /// 侧栏的宽度。
  static const double width = 232;

  /// 侧栏四边的留白。
  static const double margin = 12;

  /// 底部那一条（状态词和电源键）的内边距。
  static const double _barPad = 6;

  /// 导航项的行高。
  static const double _itemHeight = 48;

  /// 鼠标操作的平台上侧栏一直在、只有五六项：图标和字比页面里的正文大一号
  /// （行高和间隔是 [PointerDensity.nav]、[PointerDensity.navGap]）。
  static const double _denseIcon = 22;
  static const double _denseLabel = 15;

  /// 电源键中心离侧栏左边、窗口下边的距离：连上时底色从这里铺开。
  static const Offset powerCenter = Offset(
    width - margin - _barPad - PowerButton.size / 2,
    margin + _barPad + PowerButton.size / 2,
  );

  /// 连接开关的中心离侧栏左边、窗口下边的距离：鼠标操作的平台上，连上以后外框在这里略亮。
  /// 开关那一行：右边留 7（轨道的右边对着细线的右边），开关连同可点的一圈宽 56、高 36，行在侧栏底边距之上。
  static const Offset switchCenter = Offset(width - margin - 7 - 28, margin + 18);

  /// 只剩图标时的宽度：正好放下连接开关，两边各留 8。
  static const double railWidth = 72;
  static const double _railMargin = 8;

  /// 只剩图标时连接开关的中心（同 [switchCenter]）。
  static const Offset railSwitchCenter = Offset(railWidth / 2, margin + 18);

  /// 触控的平台上只剩图标时电源键的中心。
  static const Offset railPowerCenter = Offset(railWidth / 2, margin + PowerButton.size / 2);

  @override
  Widget build(BuildContext context) => OnWindowFrame(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final dense = this.dense ?? isDesktopPlatform;
    final desk = DesktopTone.of(context);
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final items = [
      (CsIcons.home, CsIconsFilled.home, l10n.navHome),
      // 鼠标操作的平台用经纬线的地球：CsSymbols 里的那一个陆地是实心的，比另外几个重
      (dense ? Icons.language : CsIcons.public, CsIconsFilled.public, l10n.navProxies),
      // 和订阅页的标题、按钮同一个词（手机底栏的位置窄，英文用短词 navProfiles）
      (CsIcons.bookmark, CsIconsFilled.bookmark, l10n.subscriptions),
      // 平板的页面标题写全称「附加规则」；鼠标操作的平台上标题和导航都用短词
      (CsIcons.playlistAdd, CsIconsFilled.playlistAdd, dense ? l10n.navRules : l10n.appendRules),
      (CsIcons.settings, CsIconsFilled.settings, l10n.navSettings),
      // 日志是一张文档：原来的四条横线和附加规则（几条横线加「+」）在只剩图标的窄侧栏里分不开。
      // 图标字体 CsSymbols 里没有文档，用 Material 图标字体里的（随框架打包）。
      if (onLogs != null) (Icons.description_outlined, Icons.description_outlined, l10n.logs),
    ];
    // 鼠标操作的平台上六项一样，选中的靠底色和字重区分，图标不换成实心的（日志没有实心的一份，
    // 齿轮变成实心时中间的圆点反过来）。平板照手机的底部栏，换成实心的
    IconData iconOf(int i, bool selected) => selected && !dense ? items[i].$2 : items[i].$1;
    // 选中的那一项上面的字和图标
    Color picked(AppTone tone) => isDesktopPlatform ? tone.sel : tone.onSel;
    Widget icon(int i, bool selected, double size) => FrameInk(
      colorOf: selected ? picked : (tone) => tone.mut,
      child: Icon(iconOf(i, selected), size: size),
    );
    // 选中的那一块底跟着外框的底色换
    final front = isDesktopPlatform ? FrameFront.maybeOf(context) : null;
    final brightness = Theme.of(context).brightness;
    final on = DesktopTone.resolve(brightness, connected: true), off = DesktopTone.resolve(brightness, connected: false);
    String wordOf(ConnectionPhase phase) => switch (phase) {
      ConnectionPhase.idle => l10n.notConnected,
      ConnectionPhase.connecting => l10n.connecting,
      ConnectionPhase.connected => direct ? l10n.connectedDirect : l10n.connected,
      ConnectionPhase.disconnecting => dense ? l10n.a11yDisconnecting : l10n.disconnecting,
      ConnectionPhase.failed => l10n.connectFailed,
    };
    final word = wordOf(phase);
    final words = ConnectionPhase.values.map(wordOf);
    // 底部那一块两边缩进多少：鼠标操作的平台上，细线、读数、状态圆点的左边对着导航图标的左边
    final double foot = dense ? 12 : 8;
    // 安全区在外面：横放的手机、平板侧边有挖孔或系统栏时，侧栏整个让开，自己的宽度不被吃掉
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SafeArea(
      // 靠页面的那一边不让：那一边的安全区归页面
      left: !rtl,
      right: rtl,
      // 弹出键盘时系统栏那一段留白不收掉：底部的电源键留在原位
      maintainBottomViewPadding: true,
      child: SizedBox(
        width: rail ? railWidth : width,
        child: Padding(
          // 触控的平台上靠屏幕的那一边多 2，和页面离另一边一样
          padding: EdgeInsetsDirectional.fromSTEB(
            rail ? _railMargin : (isDesktopPlatform ? margin : margin + 2),
            margin,
            rail ? _railMargin : margin,
            margin,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 品牌一行：和页面标题同一条基线。没有系统标题栏的平台（见 ownsTitleBar）上这一行能拖动窗口
              if (dense || !rail) _Draggable(
                child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: rail ? MainAxisAlignment.center : MainAxisAlignment.start,
                  children: [
                    // 标志的中心对着导航图标，应用名的左边对着导航文字
                    if (!rail) SizedBox(width: dense ? 11 : 8),
                    FrameInk(
                      colorOf: (tone) => tone.sel,
                      child: Builder(
                        builder: (context) => SvgPicture.asset(
                          'assets/images/logo.svg',
                          width: dense ? 24 : 22,
                          height: dense ? 24 : 22,
                          colorFilter: ColorFilter.mode(IconTheme.of(context).color!, BlendMode.srcIn),
                          // 装饰：读屏不停在一张没有名字的图上
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    if (!rail) SizedBox(width: dense ? 11 : 8),
                    if (!rail) Expanded(
                      child: FrameInk(
                        colorOf: (tone) => tone.ink,
                        child: Text(
                          l10n.appTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: dense ? 17 : AppType.s16, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ),
              if (dense || !rail) const SizedBox(height: 10),
              // 窗口很矮时导航项自己滚，底部那一条不动
              Expanded(
                child: _NavScroll(
                  // 换到露不全的一项时把它滚进来：从返回键、别的页的按钮也会换页
                  selected: dense ? null : (logsSelected && onLogs != null ? items.length - 1 : index),
                  extent: _itemHeight + Tiles.gap,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  SlideGrid(
                    count: items.length,
                    selected: logsSelected && onLogs != null ? items.length - 1 : index,
                    // 系统字号调大时跟着长高
                    itemHeight: dense ? deskExtent(context, PointerDensity.nav) : _itemHeight,
                    gap: dense ? PointerDensity.navGap : Tiles.gap,
                    radius: dense ? PointerDensity.radius : null,
                    flat: dense,
                    slabColor: isDesktopPlatform ? desk.slab : null,
                    slabLine: isDesktopPlatform ? desk.slabLine : null,
                    slabInk: isDesktopPlatform ? tone.sel : null,
                    labelOf: (i) => items[i].$3,
                    onSelect: (i) => onLogs != null && i == items.length - 1 ? onLogs!() : onDestination(i),
                    slabShader: front == null ? null : (grid, {required line}) => front.groundShader(
                      grid,
                      on: line ? on.slabLine : on.slab,
                      off: line ? off.slabLine : off.slab,
                    ),
                    slabRepaint: front,
                    itemBuilder: (context, i, selected) => rail
                        ? _RailHint(
                            items[i].$3,
                            child: Center(child: icon(i, selected, dense ? 24 : 22)),
                          )
                        : Padding(
                      padding: EdgeInsets.symmetric(horizontal: dense ? 12 : 16),
                      child: Row(
                        children: [
                          icon(i, selected, dense ? _denseIcon : 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FrameInk(
                              colorOf: selected ? picked : (tone) => tone.ink,
                              child: Text(
                                items[i].$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: dense ? _denseLabel : AppType.s14,
                                  fontWeight: dense ? (selected ? FontWeight.w700 : FontWeight.w400) : FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                    ],
                  ),
                ),
              ),
              if (status != null && !rail)
                Padding(
                  padding: EdgeInsets.fromLTRB(foot, margin, foot, 0),
                  child: OnWindowFrame(child: status!),
                ),
              SizedBox(height: rail && !dense ? 8 : margin),
              if (rail && !dense) ...[
                _RailWord(word, failed: phase == ConnectionPhase.failed),
                const SizedBox(height: 4),
                Center(child: PowerButton(phase: phase, enabled: hasSubscription, direct: direct, onTap: onPower)),
              ] else if (dense) ...[
                // 鼠标操作的平台：一条细线，下面一行是状态词和开关。不要悬浮的底和大圆键
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: rail ? 8 : foot),
                  child: OnWindowFrame(
                    child: Builder(
                      builder: (context) => SizedBox(height: 1, child: ColoredBox(color: AppTone.of(context).track)),
                    ),
                  ),
                ),
                if (rail)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    // 状态词没有地方写：放进提示。连没连上看开关和底色
                    child: _RailHint(
                      word,
                      child: OnWindowFrame(
                        child: ConnectSwitch(phase: phase, enabled: hasSubscription, onTap: onPower),
                      ),
                    ),
                  )
                else
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(foot, 8, foot - ConnectSwitch.inset, 0),
                  child: OnWindowFrame(child: LayoutBuilder(
                    builder: (context, box) {
                      final failed = phase == ConnectionPhase.failed;
                      final toggle = ConnectSwitch(phase: phase, enabled: hasSubscription, onTap: onPower);
                      // 五种状态词都写在开关旁边；差一点放不下时（英文）五个一起缩小一点，最长的那个折成两行，
                      // 这一行一直留着两行的高。差得多（字号调大）时都写在开关上面那一行，占满侧栏的宽。
                      // 按最长的那个定，换状态时字号和版式都不跳；开关始终在最下面
                      final beside = box.maxWidth - 8 - ConnectSwitch.extent;
                      final shrink = StatusWord.shrinkToFit(context, words, beside);
                      if (shrink == null) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusWord(word: word, failed: failed, maxWidth: box.maxWidth, atStart: true),
                            Align(alignment: AlignmentDirectional.centerEnd, child: toggle),
                          ],
                        );
                      }
                      return ConstrainedBox(
                        constraints: BoxConstraints(minHeight: shrink < 1 ? StatusWord.twoLines(context, shrink) : 0),
                        child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: StatusWord(word: word, failed: failed, maxWidth: beside, atStart: true, shrink: shrink),
                            ),
                          ),
                          const SizedBox(width: 8),
                          toggle,
                        ],
                      ),
                      );
                    },
                  )),
                ),
              ] else
              // 状态词和电源键：和手机的悬浮栏同一种底、同一颗键
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: tone.bar,
                  shape: const StadiumBorder(),
                  shadows: const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 2, offset: Offset(0, 1)),
                    BoxShadow(color: Color(0x40000000), blurRadius: 28, spreadRadius: -14, offset: Offset(0, 14)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(_barPad),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: LayoutBuilder(
                            builder: (context, box) =>
                                StatusWord(word: word, failed: phase == ConnectionPhase.failed, maxWidth: box.maxWidth),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PowerButton(phase: phase, enabled: hasSubscription, direct: direct, onTap: onPower),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 导航项放不下时滚动的那一块。给了 [selected]（触控的平台）时，选中的那一项一直滚进来，
/// 下面还有别的项时底边淡出。
class _NavScroll extends StatefulWidget {
  const _NavScroll({required this.selected, required this.extent, required this.child});

  final int? selected;

  /// 一项连同空隙多高。
  final double extent;
  final Widget child;

  @override
  State<_NavScroll> createState() => _NavScrollState();
}

class _NavScrollState extends State<_NavScroll> {
  final _scroll = ScrollController();
  double? _height;

  /// 底边淡出的那一段：选中的一项不留在这里面。
  static const double _fade = 16;

  @override
  void didUpdateWidget(_NavScroll old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() {
    final selected = widget.selected;
    if (selected == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final at = _scroll.position;
      final top = selected * widget.extent, bottom = top + widget.extent;
      // 露全了就不动；露不全时多滚半项，看得出那边还有
      final double to;
      if (bottom + _fade > at.pixels + at.viewportDimension && at.pixels < at.maxScrollExtent) {
        to = bottom + widget.extent / 2 - at.viewportDimension;
      } else if (top < at.pixels) {
        to = top - widget.extent / 2;
      } else {
        return;
      }
      final target = to.clamp(at.minScrollExtent, at.maxScrollExtent);
      if (MediaQuery.disableAnimationsOf(context)) return _scroll.jumpTo(target);
      _scroll.animateTo(target, duration: Motion.select, curve: Motion.slide);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.selected == null) return SingleChildScrollView(child: widget.child);
    return LayoutBuilder(
      builder: (context, box) {
        // 第一次排、转屏以后也要看一次
        if (_height != box.maxHeight) {
          _height = box.maxHeight;
          _reveal();
        }
        return BottomFade(
          extent: _fade,
          child: SingleChildScrollView(controller: _scroll, child: widget.child),
        );
      },
    );
  }
}

/// 触控的窄侧栏里电源键上面的状态词：小字居中，放不下时折行，单个长词缩小。
class _RailWord extends StatelessWidget {
  const _RailWord(this.word, {required this.failed});

  final String word;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      children: [
        for (final part in word.split(' '))
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              part,
              maxLines: 1,
              style: TextStyle(
                fontSize: AppType.s11,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: failed ? tone.bad : tone.ink,
              ),
            ),
          ),
      ],
    );
  }
}

/// 窄侧栏里一项的悬停提示：出现在侧栏外面、和这一项齐平，不盖住下一个图标。
///
/// 用键盘把焦点移到这一项上时也出，焦点离开时收起；用鼠标点出来的焦点不算。这一项的焦点
/// 在外面（导航项：[child] 是那一格里的内容）或在 [child] 里面（连接开关）都算。
class _RailHint extends StatefulWidget {
  const _RailHint(this.message, {required this.child});

  final String message;
  final Widget child;

  @override
  State<_RailHint> createState() => _RailHintState();
}

class _RailHintState extends State<_RailHint> {
  final _tip = GlobalKey<TooltipState>();

  /// 外面那一格的焦点（拿不到焦点的分组节点、焦点范围不算）。
  FocusNode? _row;
  bool _inner = false;
  bool _focused = false;
  bool _shownForFocus = false;

  @override
  void initState() {
    super.initState();
    LastInput.retain();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final found = Focus.maybeOf(context);
    final row = found is FocusScopeNode ? null : found;
    if (row == _row) return;
    _row?.removeListener(_update);
    _row = row?..addListener(_update);
  }

  @override
  void dispose() {
    _row?.removeListener(_update);
    LastInput.release();
    super.dispose();
  }

  void _update() {
    final focused = _inner || (_row?.hasPrimaryFocus ?? false);
    if (focused == _focused) return;
    _focused = focused;
    if (!focused) {
      if (_shownForFocus) {
        _shownForFocus = false;
        Tooltip.dismissAllToolTips();
      }
      return;
    }
    if (!LastInput.keyboard) return;
    // 下一帧再出：焦点从一项移到另一项时，先让上一项收起
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focused) _shownForFocus = _tip.currentState?.ensureTooltipVisible() ?? false;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Tooltip(
      key: _tip,
      message: widget.message,
      // 读屏名称已经在按钮上
      excludeFromSemantics: true,
      positionDelegate: (at) {
        final gap = at.targetSize.width / 2 + 12;
        return Offset(
          rtl ? at.target.dx - gap - at.tooltipSize.width : at.target.dx + gap,
          at.target.dy - at.tooltipSize.height / 2,
        );
      },
      child: Focus(
        // 只看里面有没有焦点，自己不要焦点
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (v) {
          _inner = v;
          _update();
        },
        child: widget.child,
      ),
    );
  }
}

/// 没有系统标题栏的平台上（见 [ownsTitleBar]）：包住的这一块能拖动窗口。别的平台原样返回。
class _Draggable extends StatelessWidget {
  const _Draggable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ownsTitleBar(defaultTargetPlatform) ? DragToMoveArea(child: child) : child;
}

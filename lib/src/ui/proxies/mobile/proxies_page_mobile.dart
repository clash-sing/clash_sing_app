import 'dart:math' as math;

import 'package:clash_sing_app/src/utils/protocol_name.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart' show isDirectMode;
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/node_list_scroll.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 节点页：顶上一排代理组（选中的是深蓝胶囊），下面是这一组的节点，拼成一组。
///
/// 未连接时内核不提供节点列表，这一页只有一句提示。
/// 主页去节点页时带上要打开的代理组；节点页切过去以后清掉。
final ValueNotifier<String?> proxiesFocusGroup = ValueNotifier(null);

/// 让节点页的搜索框拿到焦点（桌面的 Ctrl+F）：数值每加一次请求一次。
final ValueNotifier<int> proxiesSearchRequest = ValueNotifier(0);

/// 让节点页给当前这一组测速（桌面的 F5）：数值每加一次请求一次。
final ValueNotifier<int> proxiesTestRequest = ValueNotifier(0);

/// 同上，给主页里嵌着的那一份：两份都在树里，各接各的。
final ValueNotifier<int> homeTestRequest = ValueNotifier(0);

/// 系统字号是 [textScale] 倍时，节点页的双列还放不放得下节点名。
///
/// 双列每块约 164 宽，默认字号下「旗帜 + 四个字 + 三位数延迟」刚好放下。
/// 字号到 1.15 倍（真机上常见的设置）名字就会被截成「香港…」，所以只在接近默认字号时用双列。
bool proxiesGridFits(double textScale, {double columnWidth = kProxiesPhoneColumn}) =>
    // 每一列折算到默认字号下有多宽：手机双列（约 164）在 1.05 倍以内放得下；
    // 桌面一列两三百宽，字号放大到 1.5 倍也放得下，不该跟着退回单列
    columnWidth / textScale >= kProxiesPhoneColumn / 1.05;

/// 手机双列时每一块大约多宽。
const double kProxiesPhoneColumn = 164;

/// 现在用不用多列。
///
/// 手机和平板只看字号（和这一页一直以来的规则一样：默认字号下再窄的手机也是双列）。
/// 鼠标操作的平台列数跟着窗口宽度变，所以看这一列实际多宽。
bool proxiesUseGrid({required double textScale, required double columnWidth, required bool desktop}) =>
    desktop ? proxiesGridFits(textScale, columnWidth: columnWidth) : proxiesGridFits(textScale);

/// 宽 [width] 的列表区排几列、每列多宽：手机上两列；宽窗口按宽度多排几列。
(int, double) proxiesColumnsFor(double width, {bool dense = false}) {
  // 鼠标的尺寸下一格只有一行字，列可以窄一些
  final columns = (width / (dense ? 240 : 315)).floor().clamp(2, 6);
  final gap = dense ? PointerDensity.gap : Tiles.gap;
  return (columns, (width - 28 - gap * (columns - 1)) / columns);
}

/// 节点页「更多操作」面板的内容：视图（单列 / 双列）和排序。点了立即生效。
class ProxiesViewOptions extends StatelessWidget {
  const ProxiesViewOptions({
    super.key,
    required this.showLayout,
    required this.grid,
    required this.sortIndex,
    required this.sortLabels,
    required this.onLayout,
    required this.onSort,
  });

  /// 是否显示「视图」这一组。双列用不了时（系统字号放大）不显示。
  final bool showLayout;
  final bool grid;
  final int sortIndex;
  final List<String> sortLabels;
  final ValueChanged<bool> onLayout;
  final ValueChanged<int> onSort;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    Widget heading(String text) => Padding(
      padding: isDesktopPlatform ? const EdgeInsets.only(bottom: 8) : const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(fontSize: isDesktopPlatform ? 12 : 11, fontWeight: FontWeight.w700, color: tone.mut),
        ),
      ),
    );
    Widget label(String text) => FitLabel(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700));
    return SafeArea(
      // 横屏或大字号下面板比屏幕高：可以滚动
      child: SingleChildScrollView(
        padding: isDesktopPlatform
            ? const EdgeInsets.fromLTRB(DesktopLook.dialogInset, 0, DesktopLook.dialogInset, DesktopLook.dialogInset)
            : const EdgeInsets.fromLTRB(14, 0, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLayout) ...[
              heading(l10n.viewMode),
              SlideGrid(
                key: const ValueKey('proxies-view'),
                count: 2,
                columns: 2,
                itemHeight: pointerExtent(48),
                selected: grid ? 1 : 0,
                labelOf: (i) => i == 0 ? l10n.viewList : l10n.viewGrid,
                onSelect: (i) => onLayout(i == 1),
                itemBuilder: (context, i, selected) => label(i == 0 ? l10n.viewList : l10n.viewGrid),
              ),
              const SizedBox(height: 16),
            ],
            heading(l10n.sortBy),
            SlideGrid(
              key: const ValueKey('proxies-sort'),
              count: sortLabels.length,
              itemHeight: pointerExtent(48),
              selected: sortIndex,
              labelOf: (i) => sortLabels[i],
              onSelect: onSort,
              itemBuilder: (context, i, selected) => label(sortLabels[i]),
            ),
          ],
        ),
      ),
    );
  }
}

class ProxiesPageMobile extends StatefulWidget {
  const ProxiesPageMobile({super.key, this.embedded = false, this.group});

  /// 嵌在别的页里（电脑和平板上的主页）：没有页面标题和工具栏；只管 [group] 这一个代理组，
  /// 上面一行写有多少个节点，右边是「测速」。电脑上还有去节点页的入口，下面是单列的节点；
  /// 平板上写组名，节点和节点页一样按宽度排几列。别的代理组、搜索、排序都在节点页。
  final bool embedded;

  /// 嵌入时显示哪个代理组（主页正在用的那一个）。不给或找不到时什么组都不显示。
  final String? group;

  @override
  State<ProxiesPageMobile> createState() => _ProxiesPageMobileState();
}

class _ProxiesPageMobileState extends State<ProxiesPageMobile>
    with TickerProviderStateMixin {
  TabController? _tabController;
  final _tabsScroll = ScrollController();

  /// 点了自动选节点的分组里的节点：让上面那句说明晃一下。
  final _autoGroupNudge = Nudge();

  bool get _connected => context.read<VpnBloc>().state.proxyState is ProxyStarted;

  /// 桌面上的能力（搜索、工具栏、右键菜单）：跟着平台走，窗口拖窄了也在；
  /// 宽屏的平板走桌面主框架时也有。
  bool get _desktop => isDesktopPlatform || DesktopShellScope.has(context);

  /// 按鼠标的尺寸排（见 [PointerDensity]）：只跟平台走。平板走桌面主框架时仍按手指的尺寸。
  bool get _dense => isDesktopPlatform;

  /// 鼠标操作的平台上嵌在主页里：比一张表宽时排成多列，不够宽时是一张表；不看节点页选的视图。
  /// 主页上面的曲线铺满内容区，节点也铺满，不在右边空出一大块。
  bool get _embeddedDesk => widget.embedded && _dense;

  /// 单列最宽这么多（含左右各 14 的边）：平板上一行 640，名字和延迟不隔着整个屏幕。
  /// 鼠标操作的平台上是一张表，铺满，宽了几列按比例分（[DesktopLook.extraColumn]）。
  double get _tableMaxWidth => _dense ? double.infinity : shellColumnMaxWidth + 28;

  /// 现在是不是左边一列代理组的排法。由页面的宽度定（[_railFor]），排版时写进来。
  bool _rail = false;

  /// 鼠标操作的平台上的节点页（不是嵌在主页里的那一份）够宽时：代理组排成左边一列，每一组写
  /// 怎么选和选中的节点；右边是这一组的节点。组多的时候上面一排标签放不下，也看不出各组选了谁。
  /// 门槛按系统字号折算。
  bool _railFor(double width) =>
      _dense && !widget.embedded && width / MediaQuery.textScalerOf(context).scale(1) >= 1000;

  /// 左边那一列多宽（跟着系统字号变宽）。
  double get _railWidth => scaledExtent(context, 232);

  /// 单列的表有宽度上限时，表上面那几行右边多留多少：它们的右边跟着表的右边收。[width] 是整个列表区的宽度。
  double _tableEnd(BuildContext context, double width) =>
      _gridAt(context, width) ? 0 : math.max(0.0, width - _tableMaxWidth);

  /// 这么宽的列表区里节点排成多列（格子），不是一张表。
  bool _gridAt(BuildContext context, double width) =>
      (_embeddedDesk || SettingsStorage().proxiesViewMode == 0) &&
      proxiesUseGrid(
        textScale: MediaQuery.textScalerOf(context).scale(1),
        columnWidth: proxiesColumnsFor(width, dense: _dense).$2,
        desktop: _dense,
      );

  /// 搜索（桌面的工具栏里）：按名字筛这一组的节点。
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// 包着节点列表：从搜索框按向下键，焦点交给它里面的第一块。
  final _resultsFocus = FocusNode(skipTraversal: true, canRequestFocus: false);
  String _query = '';

  /// 每换一次搜索词是一个新的对象，没在搜索时是 null：结果总从第一条看起，清空以后回到原来的地方。
  Object? _searchRun;

  void _setQuery(String query) => setState(() {
    if (query.trim() != _query.trim()) _searchRun = query.trim().isEmpty ? null : Object();
    _query = query;
  });

  /// 现在看的是哪一组、有哪些组：给快捷键触发的测速用（按钮自己手里有）。
  ProxiesState? _shownState;
  TabController? _shownController;

  void _testFromShortcut() {
    final state = _shownState, controller = _shownController;
    if (!mounted || state == null || controller == null || state.groups.isEmpty) return;
    // 嵌入的那一份没有要显示的组时写着没有节点：不去测看不见的那一组
    if (widget.embedded && !state.groups.any((g) => g.tag == widget.group)) return;
    _testCurrentGroup(state, controller);
  }

  /// 对当前标签对应的分组测速。
  void _testCurrentGroup(ProxiesState state, TabController controller) {
    final l10n = S.of(context);
    // 没连接：测不了。引到电源键上，不弹「请先启动代理」
    if (!_connected) return hintPower(context, l10n.tapPowerHint);
    final index = controller.index < state.groups.length ? controller.index : 0;
    final tag = state.groups[index].tag;
    // 节点数取所有分组里不同名字的总数：嵌套分组的成员也会被测到，宁可估多
    final nodeCount = {for (final g in state.groups) ...?g.items?.map((i) => i.tag)}.length;
    // 上一次的整组估算撤下；这一次只有真的退回整组测速时才登记，从那一刻起算
    latencyVerdicts.clearTested(tag);
    // 带侧栏的框架里，主页的「当前节点」同时看主页测速键记的那一份：一起撤下。那一份记在这一组
    // 一路选下去的最里面那个组名下
    if (touchShellOf(context)) {
      for (final group in {tag, ..._resolveSelectedItem(state, tag, {}).$1}) {
        latencyVerdicts.clearTested(homeLatencyKey(group));
      }
    }
    context.read<ProxiesCubit>().testGroup(
      groupTag: tag,
      onFallback: () => latencyVerdicts.markTested(tag, nodeCount: nodeCount),
    );
    markLatencyTesting();
    // 看得见的反馈是图标摆一下、数字变淡；读屏收不到，播报一句
    SemanticsService.sendAnnouncement(View.of(context), l10n.a11yLatencyTesting, Directionality.of(context));
  }

  void _focusSearch() {
    if (mounted && _searchFocus.context != null) _searchFocus.requestFocus();
  }


  /// 桌面的工具栏：搜索框，右边是排序和单列 / 双列。
  ///
  /// 排序和视图是设一次就不常动的偏好：做成和「测速」一样的面板色胶囊，不用深蓝。
  /// 这一页的深蓝只留给「正在用的」：代理组标签和选中的节点。
  Widget _buildToolbar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, full) => _buildToolbarRow(context, _tableEnd(context, full.maxWidth)),
    );
  }

  /// 带下拉箭头的胶囊。鼠标操作的平台上两边都缩进 10：箭头画出来的边比图标的框往里 4.5。
  EdgeInsets get _menuPadding => _dense
      ? const EdgeInsets.only(left: DesktopLook.textIndent, right: DesktopLook.textIndent - 4.5)
      : const EdgeInsets.only(left: 14, right: 8);

  /// 带下拉箭头的胶囊里的「名称 值」：鼠标操作的平台上名称淡、值重，平板上是一段同样的字。
  Widget _menuLabel(BuildContext context, String label, String value, CapsuleSize size) => _dense
      ? CapsuleValueLabel(label: label, value: value, size: size)
      : CapsuleLabel(S.of(context).labeledValue(label, value), size: size, color: AppTone.of(context).ink);

  /// 工具栏那一行。[extraEnd] 是右边多留出来的宽度。
  Widget _buildToolbarRow(BuildContext context, double extraEnd) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final modes = ProxiesSortMode.values;
    final sort = SettingsStorage().proxiesSortMode;
    final grid = SettingsStorage().proxiesViewMode == 0;
    final barSize = _dense ? CapsuleSize.action : CapsuleSize.header;
    return Padding(
      // 电脑上和下面一层（代理组标签，或分栏时的列头）隔开 10：三层叠在一起时看得出层次
      padding: EdgeInsetsDirectional.fromSTEB(14, _dense ? 2 : 6, 14 + extraEnd, _dense ? 10 : 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          // 多列能不能用按整个列表区的宽度算（和列表是同一条判断）：右边留出来的 extraEnd 要加回去
          final showLayout = proxiesUseGrid(
            textScale: scale,
            columnWidth: proxiesColumnsFor(box.maxWidth + 28 + extraEnd, dense: _dense).$2,
            desktop: _dense,
          );
          // 窄的时候先让出视图切换，再让出排序；搜索框一直在
          final roomForSort = box.maxWidth >= 380;
          final roomForLayout = showLayout && box.maxWidth >= 480;
          // 手机上是两列，叫「双列」；宽窗口按宽度排三到六列，叫「多列」
          final gridLabel = proxiesColumnsFor(box.maxWidth + 28 + extraEnd, dense: _dense).$1 > 2 ? l10n.viewMulti : l10n.viewGrid;
          // 排序或视图让出去了：留一颗「…」，进原来的面板，不让它们没有入口
          final overflow = !roomForSort || (showLayout && !roomForLayout);
          return Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: SearchBox(
                      key: const ValueKey('proxies-search'),
                      controller: _search,
                      focusNode: _searchFocus,
                      hint: l10n.searchProxies,
                      dense: _dense,
                      onChanged: _setQuery,
                      // 回车：选现在列出来的第一个
                      onSubmitted: () {
                        // 搜索框是空的时候不选：按一下回车不该把节点换了
                        final first = _query.trim().isEmpty ? null : _firstMatchNow();
                        if (first != null) _pick(first.$1, first.$2);
                      },
                      // 向下：直接走到结果的第一块（中间隔着代理组标签那一排，不在那里停）
                      onArrowDown: () => _resultsFocus.traversalDescendants.firstOrNull?.requestFocus(),
                    ),
                  ),
                ),
              ),
              if (roomForSort) ...[
                SizedBox(width: _dense ? 8 : 12),
                Builder(
                  builder: (anchor) => Capsule(
                    key: const ValueKey('proxies-sort-inline'),
                    size: barSize,
                    grow: false,
                    padding: _menuPadding,
                    color: tone.card,
                    semanticLabel: '${l10n.sortBy}${l10n.a11ySeparator}${_sortLabel(context, sort)}',
                    onTap: () {
                      showMenuBelow(anchor, [
                        for (final mode in modes)
                          ContextMenuItem(
                            label: _sortLabel(context, mode),
                            checked: mode == sort,
                            onSelected: () => setState(() => SettingsStorage().proxiesSortMode = mode),
                          ),
                      ]);
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _menuLabel(context, l10n.sortBy, _sortLabel(context, sort), barSize),
                        Icon(CsIcons.expandMore, size: 18, color: tone.mut),
                      ],
                    ),
                  ),
                ),
              ],
              if (roomForLayout) ...[
                const SizedBox(width: 8),
                Builder(
                  builder: (anchor) => Capsule(
                    key: const ValueKey('proxies-view-inline'),
                    size: barSize,
                    grow: false,
                    padding: _menuPadding,
                    color: tone.card,
                    // 写的是现在的样子
                    semanticLabel: '${l10n.viewMode}${l10n.a11ySeparator}${grid ? gridLabel : l10n.viewList}',
                    // 和旁边的「排序」一样：点了出菜单，当前那一项打勾
                    onTap: () {
                      showMenuBelow(anchor, [
                        for (final (label, toGrid) in [(l10n.viewList, false), (gridLabel, true)])
                          ContextMenuItem(
                            label: label,
                            checked: toGrid == grid,
                            onSelected: () => setState(() => SettingsStorage().proxiesViewMode = toGrid ? 0 : 1),
                          ),
                      ]);
                    },
                    // 和旁边的「排序 默认」一样写成「前缀 + 现在的值」，后面带下拉箭头：看得出是一个视图选项
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _menuLabel(context, l10n.viewMode, grid ? gridLabel : l10n.viewList, barSize),
                        Icon(CsIcons.expandMore, size: 18, color: tone.mut),
                      ],
                    ),
                  ),
                ),
              ],
              if (overflow) ...[
                const SizedBox(width: 8),
                RoundIconButton(
                  key: const ValueKey('proxies-more'),
                  icon: CsIcons.moreHoriz,
                  tooltip: l10n.moreActions,
                  onTap: () => _showViewOptions(context),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// 点了一个节点（或者在搜索框里按了回车）。
  void _pick(ClientGroup group, ClientGroupItem item) {
    final l10n = S.of(context);
    // 没连接：选不了。引到电源键上，不弹「请先启动代理」
    if (!_connected) return hintPower(context, l10n.tapPowerHint);
    if (group.selectable) {
      context.read<ProxiesCubit>().selectProxy(groupTag: group.tag, outboundTag: item.tag);
      return;
    }
    // 自动选节点的分组：列表上面一直写着「这个分组自动选节点，不能手动选」，点了让那句话
    // 晃一下，不另弹提示。系统关了动画时晃不了，把话写出来；否则给读屏播报一句
    _autoGroupNudge.fire();
    if (MediaQuery.disableAnimationsOf(context)) {
      SnackBarUtil.show(l10n.autoGroupHint);
    } else {
      SemanticsService.sendAnnouncement(View.of(context), l10n.autoGroupHint, Directionality.of(context));
    }
  }

  @override
  void initState() {
    super.initState();
    // 嵌入的那一份不接这些：「打开哪个代理组」、F5、Ctrl+F 都是给完整的节点页的。
    // 两份都接的话，先响应的一份把请求拿走，节点页就收不到了
    if (!widget.embedded) {
      proxiesFocusGroup.addListener(_applyFocus);
      proxiesSearchRequest.addListener(_focusSearch);
      proxiesTestRequest.addListener(_testFromShortcut);
      // 鼠标操作的平台：连接请求被接受或者收掉了，「还没有连接」那一条跟着重画
      if (isDesktopPlatform) connectPreparing.addListener(_onLatencyVerdict);
    } else {
      homeTestRequest.addListener(_testFromShortcut);
    }
    latencyVerdicts.tick.addListener(_onLatencyVerdict);
  }

  /// 测速的超时过了：没有结果的节点从「--」换成「超时」，重画一次。
  /// 逐个测速结束时也用它重画，列表重新排序。
  /// 连接请求的准备阶段开始、结束时也用它重画。
  void _onLatencyVerdict() {
    if (mounted) setState(() {});
  }

  final ProxiesOrder _order = ProxiesOrder();

  /// 按设置的排序方式排好的成员；逐个测速进行中保持原来的顺序。
  List<ClientGroupItem> _sorted(ClientGroup group) =>
      _order.sort(group.tag, group.items, SettingsStorage().proxiesSortMode, hold: latencyVerdicts.testing);

  /// [group] 里的节点测速失败了：和行里写「超时」用同一个判断。
  bool _nodeFailed(ClientGroup group, ClientGroupItem node) =>
      latencyVerdicts.timedOut(group.tag, urlTestTime: node.urlTestTime, node: node.tag);

  /// 每个分组上一次快速切换选出的成员，和那时选中的以外有没有测通而且没判为失败的（表头据此写列的是哪些）。
  final Map<String, ({List<String> tags, bool fast})> _lastPicks = {};

  /// 主页的快速切换（见 [quickPicks]）。逐个测速期间沿用这一组上一次选出的成员和顺序（取最新的节点对象，
  /// 延迟照常更新），不然每回来一个结果成员就可能换掉、位置挪动；测完再选（[_onLatencyVerdict]）。
  /// 选中的不在上一次的成员里（在节点页换了节点）时重新选：选中的总要在。
  List<ClientGroupItem> _quickPicks(ClientGroup group) {
    final items = _sorted(group);
    final last = _lastPicks[group.tag];
    if (latencyVerdicts.testing && last != null && last.tags.contains(group.selected)) {
      final byTag = {for (final item in items) item.tag: item};
      return [for (final tag in last.tags) ?byTag[tag]];
    }
    final picked = quickPicks(
      items,
      selected: group.selected,
      isGroup: _isGroupType,
      failed: (n) => _nodeFailed(group, n),
    );
    _lastPicks[group.tag] = (
      tags: [for (final item in picked) item.tag],
      fast: picked.any(
        (n) => !_isGroupType(n.type) && n.tag != group.selected && n.urlTestTime != 0 && n.urlTestDelay > 0,
      ),
    );
    return picked;
  }

  /// 快速切换这一次选出的成员里，选中的以外有没有测通的：表头和列表用同一次选取的结果，
  /// 逐个测速期间列表沿用上一次的成员，表头也沿用那时的判断。
  bool _quickPicksFast(ClientGroup group) {
    _quickPicks(group);
    return _lastPicks[group.tag]!.fast;
  }

  /// 现在这一组里，按现在的排序和搜索词，排第一的是谁。回车时现算：输入和回车落在同一帧时，
  /// 列表还没按新的搜索词重建，上一帧记下的第一项是旧的。
  (ClientGroup, ClientGroupItem)? _firstMatchNow() {
    final controller = _tabController;
    final groups = context.read<ProxiesCubit>().state.groups;
    if (controller == null || groups.isEmpty) return null;
    final group = groups[controller.index.clamp(0, groups.length - 1)];
    final items = filterGroupItems(_sorted(group), _search.text);
    return items.isEmpty ? null : (group, items.first);
  }

  /// 切到主页选的那个代理组。它不是分组（是单个节点）或还没加载到时不动。
  void _applyFocus() {
    final tag = proxiesFocusGroup.value;
    final before = _tabController;
    if (tag == null || before == null || !mounted) return;
    // 这一页藏着的时候没有跟着重建：先对上现在有哪些组
    final state = _shownState = context.read<ProxiesCubit>().state;
    _syncTabController(state.groups);
    final controller = _tabController;
    if (controller != before) setState(() {});
    final index = state.groups.indexWhere(
      (g) => g.tag == tag,
    );
    proxiesFocusGroup.value = null;
    if (index < 0 || controller == null) return;
    // 指名要看这个组：清掉搜索词，不然这个组的成员可能被上一次的搜索词筛空
    if (_search.text.isNotEmpty || _query.isNotEmpty) {
      _search.clear();
      _setQuery('');
    }
    if (index != controller.index) controller.index = index;
  }

  @override
  void dispose() {
    proxiesFocusGroup.removeListener(_applyFocus);
    proxiesSearchRequest.removeListener(_focusSearch);
    proxiesTestRequest.removeListener(_testFromShortcut);
    homeTestRequest.removeListener(_testFromShortcut);
    connectPreparing.removeListener(_onLatencyVerdict);
    _search.dispose();
    _searchFocus.dispose();
    _resultsFocus.dispose();
    latencyVerdicts.tick.removeListener(_onLatencyVerdict);
    _tabController?.dispose();
    _tabsScroll.dispose();
    _autoGroupNudge.dispose();
    super.dispose();
  }

  List<GlobalKey> _tabKeys = [];

  /// 左边那一列（见 [_buildGroupRail]）每一组一个，和 [_tabKeys] 一样用来把选中的组滚出来。
  List<GlobalKey> _railKeys = [];

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {});
    _revealGroup(MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.select);
  }

  /// 上一次排版时是不是左边一列代理组的排法。
  bool? _railBefore;

  /// 下一帧把正在看的代理组滚出来，不带动画：标签和左边那一列刚换过，或者里面的组变了。
  void _revealGroupNextFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _revealGroup(Duration.zero);
  });

  /// 正在看的代理组在屏幕外时，顶上的标签（或左边那一列）滚到看得见它的地方。
  void _revealGroup(Duration duration) {
    final index = _tabController?.index ?? 0;
    final keys = _rail ? _railKeys : _tabKeys;
    final target = index < keys.length
        ? keys[index].currentContext
        : null;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: duration,
        curve: Motion.slide,
      );
    }
  }

  /// 排序和视图：一块面板（手机上从底部升起，鼠标操作的平台上在窗口中间）。点了立即生效，
  /// 面板不关，点外面关闭。
  Future<void> _showViewOptions(BuildContext context) async {
    // 这一页现在多宽。面板开着的时候窗口可能被拉宽拉窄：每次重建面板时现量
    double pageWidthNow() {
      final box = this.context.findRenderObject();
      return box is RenderBox && box.hasSize ? box.size.width : MediaQuery.sizeOf(context).width;
    }

    final l10n = S.of(context);
    await showPanelSheet<void>(
      context,
      label: '${l10n.sortBy}${l10n.a11ySeparator}${l10n.viewMode}',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final modes = ProxiesSortMode.values;
          void changed() {
            setSheet(() {});
            if (mounted) setState(() {});
          }

          return ProxiesViewOptions(
            // 多列用不了时（见 proxiesUseGrid）不显示这一组，免得选了没反应。和列表用同一条判断：
            // 电脑上按这一页现在多宽算
            showLayout: proxiesUseGrid(
              textScale: MediaQuery.textScalerOf(sheetContext).scale(1),
              columnWidth: proxiesColumnsFor(pageWidthNow(), dense: _dense).$2,
              desktop: _dense,
            ),
            grid: SettingsStorage().proxiesViewMode == 0,
            sortIndex: modes.indexOf(SettingsStorage().proxiesSortMode),
            sortLabels: [for (final m in modes) _sortLabel(sheetContext, m)],
            onLayout: (grid) {
              SettingsStorage().proxiesViewMode = grid ? 0 : 1;
              changed();
            },
            onSort: (i) {
              SettingsStorage().proxiesSortMode = modes[i];
              changed();
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 主页嵌着一份，节点页是另一份，两份都留在树里。导航的分支藏起来、重新显示时 TickerMode 会变：
    // 藏着的时候不跟着每一次测速结果重建，回来的那一帧读现在的。排序和视图的偏好改了不发通知，
    // 也是回来时重建这一次重新读
    final showing = TickerMode.valuesOf(context).enabled;
    // 测速结论只属于「这一次连接 + 这个订阅」：断开、重连、换订阅都清
    latencyVerdicts.useScope((
      context.select<ProfileCubit, int>((c) => c.state.profileId),
      context.select<VpnBloc, bool>((b) => b.state.proxyState is ProxyStarted),
    ));
    final state =
        context.select<ProxiesCubit, ProxiesState?>((c) => showing ? c.state : null) ??
        _shownState ??
        context.read<ProxiesCubit>().state;
    _syncTabController(state.groups);
    final controller = _tabController;
    final l10n = S.of(context);
    _shownState = state;
    _shownController = controller;
    // 嵌入时只管指定的那一组：控制器对到它（测速、选节点都按控制器现在指的组）
    // 找不到要显示的那一组（直连、默认出站不是分组）：什么组都不显示，不拿别的组顶上
    var missing = false;
    if (widget.embedded && controller != null) {
      final want = widget.group == null ? -1 : state.groups.indexWhere((g) => g.tag == widget.group);
      missing = want < 0;
      if (want >= 0 && want != controller.index) controller.index = want;
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.embedded)
            LayoutBuilder(builder: (context, full) => Padding(
              padding: EdgeInsets.fromLTRB(
                14 - PageTitle.edgeInset,
                12,
                14 - PageTitle.edgeInset + (!_dense ? 0 : _titleEnd(full.maxWidth)),
                0,
              ),
              child: PageTitle(
                title: l10n.navProxies,
                actions: controller == null
                    ? const []
                    : [
                        // 低频的设置（怎么排、怎么摆）收进「…」；高频的测速带着字
                        // 两颗键和下面的列表一起淡入（连上以后才有）
                        // 桌面的工具栏里排序和视图已经摆出来了，不再要这颗「…」
                        if (!_desktop)
                        _Appear(
                          child: RoundIconButton(
                            key: const ValueKey('proxies-more'),
                            icon: CsIcons.moreHoriz,
                            tooltip: l10n.moreActions,
                            onTap: () => _showViewOptions(context),
                          ),
                        ),
                        _Appear(child: _testCapsule(state, controller)),
                      ],
              ),
            )),
            // 连上 / 断开时，这一页的内容整块换：新的淡入，旧的立即撤掉
            // （旧的那一份还连着已经释放的标签控制器，不能留着淡出）
            Expanded(
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                reverseDuration: Duration.zero,
                layoutBuilder: (current, previous) =>
                    Stack(fit: StackFit.expand, children: [...previous, ?current]),
                child: controller == null || missing
                    ? KeyedSubtree(
                        key: const ValueKey('proxies-offline'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
              // 没有代理组时说明原因，不留白屏：
              // - 一个订阅都没有：节点要导入订阅才有（这时电源键是去添加订阅，不说「连接」）
              // - 连上了但配置里没有代理组：暂无节点（不说「连接后才能看到」）
              // - 有订阅、没连接：连接后才能看到
              Expanded(
                child: _buildNoGroups(
                  hasProfile: context.select<ProfileCubit, bool>((c) => c.state.profileId > 0),
                  connected: context.select<VpnBloc, bool>((b) => b.state.proxyState is ProxyStarted),
                ),
              ),
                          ],
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('proxies-online'),
                        child: LayoutBuilder(builder: (context, page) {
                          final rail = _rail = _railFor(page.maxWidth);
                          if (rail != (_railBefore ?? rail)) _revealGroupNextFrame();
                          _railBefore = rail;
                          final column = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
              // 鼠标操作的平台、没连接：列表看得到，但换节点和测延迟要连接后才行。说一句，给一颗「连接」
              // 只在停着的时候给：连接中、断开中不写（这时再点「连接」会重发一次启动）。平板不给
              // 连接请求已经被接受、前置检查还在走的那一段也不写（内核还停着，但已经在连）
              if (_dense &&
                  !widget.embedded &&
                  !connectPreparing.value &&
                  context.select<VpnBloc, bool>((b) => b.state.proxyState is ProxyStopped))
                _buildNotConnectedNote(),
              // 直连时也写一句：选着的节点照旧高亮，不写会以为还在用它。主页上嵌的那一份由主页自己写
              if (!widget.embedded &&
                  context.select<VpnBloc, bool>(
                    (b) => b.state.proxyState is ProxyStarted && isDirectMode(b.state.clashMode?.currentMode),
                  ))
                _buildDirectNote(),
              if (_desktop && !widget.embedded) _buildToolbar(context),
              if (widget.embedded)
                _buildEmbeddedHeader(state, controller)
              else if (!rail)
                _buildGroupTabs(state, controller),
              Expanded(
                // 换代理组时这一组的列表淡入（和设计稿一致，不做左右滑动翻页）
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : Motion.fade,
                  reverseDuration: Duration.zero,
                  child: KeyedSubtree(
                    // 按组名，不按第几个：前面多出一个组时这一份列表不重建
                    key: ValueKey(state.groups[controller.index.clamp(0, state.groups.length - 1)].tag),
                    child: Focus(focusNode: _resultsFocus, child: _buildGroupPage(
                      state,
                      state.groups[controller.index.clamp(
                        0,
                        state.groups.length - 1,
                      )],
                    )),
                  ),
                ),
              ),
                          ],
                        );
                          if (!rail) return column;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(width: _railWidth, child: _buildGroupRail(state, controller)),
                              SizedBox(width: 1, child: ColoredBox(color: AppTone.of(context).track)),
                              Expanded(child: column),
                            ],
                          );
                        }),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 标题那一行右边多留多少：「测速」的右边和下面节点那一栏的右边对齐。
  double _titleEnd(double width) {
    // 标题比下面的列表先排：这里先按宽度定下是不是左右分栏，表的上限跟着它
    _rail = _railFor(width);
    return _tableEnd(context, _rail ? width - _railWidth - 1 : width);
  }

  /// 左边那一列：一组一行，组名下面一行小字写怎么选（手动 / 自动）和现在选中的节点。
  /// 现在看的那一组用选中行的底色，名字是深蓝的粗体。
  Widget _buildGroupRail(ProxiesState state, TabController controller) {
    final l10n = S.of(context);
    final shown = controller.index.clamp(0, state.groups.length - 1);
    String way(ClientGroup g) => switch (g.type) {
      OutboundType.selector => l10n.groupManual,
      OutboundType.urltest => l10n.groupAuto,
      _ => g.type,
    };
    // 一次排出全部的组（不按需排）：换到屏幕外的组时要找得到那一行，才能把它滚出来（见 _onTabChanged）
    return BottomFade.onMac(
      child: SingleChildScrollView(
        key: const ValueKey('proxies-group-rail'),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var i = 0; i < state.groups.length; i++) _buildRailRow(state.groups[i], i, shown, controller, way)],
        ),
      ),
    );
  }

  /// 左边那一列里的一组：组名，下面一行小字写怎么选和选中的节点。
  Widget _buildRailRow(
    ClientGroup group,
    int i,
    int shown,
    TabController controller,
    String Function(ClientGroup) way,
  ) {
    final tone = AppTone.of(context);
    final selected = i == shown;
    final chosen = group.selected;
    final note = chosen.isEmpty ? way(group) : '${way(group)} · ${displayNodeName(chosen)}';
    return Padding(
      key: i < _railKeys.length ? _railKeys[i] : null,
      padding: const EdgeInsets.only(bottom: 2),
      child: HoverBuilder(
        builder: (context, hovered) => Tile(
          radius: PointerDensity.rowRadius,
          selected: selected,
          adapt: false,
          color: selected
              ? DesktopLook.selectedFill(tone)
              : hovered
              ? DesktopLook.hover(tone)
              : tone.card.withValues(alpha: 0),
          padding: const EdgeInsets.symmetric(horizontal: DesktopLook.textIndent, vertical: 6),
          minHeight: deskExtent(context, PointerDensity.cell),
          onTap: () => controller.animateTo(i),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                group.tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppType.s14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? tone.sel : tone.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppType.s12, color: tone.mut),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isGroupType(String type) => type == OutboundType.selector || type == OutboundType.urltest;

  /// 嵌入时列表上面的一行：有多少个节点（自动选择的组多一个标记），右边「测速」和去节点页看全部代理组的入口。
  Widget _buildEmbeddedHeader(ProxiesState state, TabController controller) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final shown = state.groups[controller.index.clamp(0, state.groups.length - 1)];
    if (!_dense) return _buildTouchEmbeddedHeader(state, controller, shown);
    // 宽的时候下面是铺满的多列（见 [_embeddedDesk]），这一行也铺满
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 2, 14, 2),
      child: Row(
        children: [
          // 有多少个可选的。组名和「手动选择」不写（节点页里有）；自动选择才写
          Expanded(
            child: KeyedSubtree(
              key: const ValueKey('proxies-embedded-group'),
              // 这一段有多宽就排多少：窄到放不下时先把「自动选择」的标记让出去
              child: LayoutBuilder(
                builder: (context, box) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  // 主页是快速切换：节点多时只列选中的和最快的 8 个（见 [quickPicks]），这里写清楚列了几个。
                  // 只数节点：嵌套的代理组不算（订阅页写的也是节点数）
                  final nodes = (shown.items ?? const <ClientGroupItem>[]).where((i) => !_isGroupType(i.type)).toList();
                  final listed = _quickPicks(shown).where((i) => !_isGroupType(i.type)).length;
                  final note = listed == nodes.length
                      ? l10n.quickSwitchTotal(nodes.length)
                      // 和 [quickPicks] 同一个判据：选中的以外，测通而且没判为失败的
                      : _quickPicksFast(shown)
                      ? l10n.quickSwitchShown(listed, nodes.length)
                      : l10n.quickSwitchUntested(nodes.length);
                  // 手动选择是平常的情形，不写。自动选择要写：它决定了下面的行能不能点
                  final pill = !shown.selectable && box.maxWidth >= 150 * scale;
                  return Row(
                children: [
                  // 字号放大、窗口窄时标题也放不下：先让说明，再截断标题
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(0.0, box.maxWidth - 8)),
                    child: Text(
                      l10n.quickSwitch,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: tone.ink),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 写不全就整句不写：「共 8 个…」不说明什么
                  Flexible(
                    child: LayoutBuilder(
                      builder: (context, room) {
                        final style = TextStyle(fontSize: 12, color: tone.mut);
                        if (textLineWidth(context, note, style) > room.maxWidth) return const SizedBox.shrink();
                        return Text(note, maxLines: 1, softWrap: false, style: style);
                      },
                    ),
                  ),
                  if (pill) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      // 自动选择是深色的标记：它决定了下面的行能不能点
                      color: tone.sel,
                    ),
                    child: Text(
                      l10n.groupAuto,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: AppType.s10,
                        fontWeight: FontWeight.w700,
                        color: tone.onSel,
                      ),
                    ),
                  ),
                  ],
                ],
              );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          _testCapsule(state, controller),
          const SizedBox(width: 6),
          Capsule(
            key: const ValueKey('proxies-all-groups'),
            size: CapsuleSize.header,
            grow: false,
            // 箭头画出来的边比图标的框往里 6：看得见的边正好缩进 10
            padding: const EdgeInsets.only(left: 14, right: DesktopLook.textIndent - 6),
            color: tone.card,
            semanticLabel: l10n.allNodes,
            onTap: () {
              // 节点页打开的就是这一组
              proxiesFocusGroup.value = shown.tag;
              context.go(AppRouter.proxies);
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CapsuleLabel(l10n.allNodes, size: CapsuleSize.header, color: tone.ink),
                Icon(CsIcons.chevronRight, size: 18, color: tone.mut),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 平板的主页上，节点列表上面的一行：这一组在订阅里的名字、有多少个节点，右边是「测速」。
  /// 去节点页的入口在旁边的侧栏里，不重复放。
  Widget _buildTouchEmbeddedHeader(ProxiesState state, TabController controller, ClientGroup shown) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final items = shown.items ?? const [];
    final nodeCount = items.where((i) => !_isGroupType(i.type)).length;
    return Padding(
      // 左边和下面拼块里的字对齐。高度就是「测速」可点的 48，和主页左栏的出口 IP 那一行一样高
      padding: const EdgeInsetsDirectional.fromSTEB(28, 0, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              key: const ValueKey('proxies-embedded-group'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shown.tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w700, color: tone.ink),
                  ),
                  Text(
                    // 只数节点：嵌套的代理组不算（订阅页写的也是节点数）。里面全是代理组时写一共几项
                    nodeCount == 0 && items.isNotEmpty ? l10n.proxyGroupCount(items.length) : l10n.nodesCount(nodeCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, height: 1.2, color: tone.mut),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _testCapsule(state, controller),
        ],
      ),
    );
  }

  /// 「测速」：给现在这一组测速。
  Widget _testCapsule(ProxiesState state, TabController controller) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    return Capsule(
      key: const ValueKey('proxies-test'),
      size: CapsuleSize.header,
      grow: false,
      padding: EdgeInsets.only(left: 12, right: _dense ? DesktopLook.textIndent : 15),
      // 面板底色、正文色的字：深蓝只留给「选中」，这一页选中的是代理组标签和节点
      color: tone.card,
      semanticLabel: l10n.testLatency,
      // 对当前 Tab 对应的分组测速
      onTap: () => _testCurrentGroup(state, controller),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 测速时图标摆一下，延迟数字变淡
          SweepIcon(icon: CsIcons.speed, size: 19, color: tone.ink),
          const SizedBox(width: 6),
          // 上提的比例是真机上量的（这一档自带）：不提时只低约 0.7，按默认比例提会偏高
          CapsuleLabel(l10n.speedTestShort, size: CapsuleSize.header, color: tone.ink),
        ],
      ),
    );
  }

  /// 「直连，不经过节点」。鼠标操作的平台上和「还没有连接」那一条同一种底；触控的平台上有底色的才能点，只写字。
  Widget _buildDirectNote() {
    final tone = AppTone.of(context);
    final text = Text(
      S.of(context).directNoProxy,
      style: TextStyle(fontSize: 12, height: 1.4, color: _dense ? tone.ink : tone.mut),
    );
    if (!_dense) return Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: text);
    return LayoutBuilder(
      builder: (context, full) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14 + _tableEnd(context, full.maxWidth), 8),
        child: DecoratedBox(
          decoration: BoxDecoration(color: DesktopLook.fill(tone), borderRadius: PointerDensity.rowRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DesktopLook.textIndent, vertical: 8),
            child: text,
          ),
        ),
      ),
    );
  }

  Widget _buildNotConnectedNote() {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 窗口很宽时和工具栏停在同一条右边线（跟着下面的表收），「连接」不离说明太远
    return LayoutBuilder(builder: (context, full) => Padding(
      padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14 + _tableEnd(context, full.maxWidth), 8),
      child: DecoratedBox(
        key: const ValueKey('proxies-not-connected'),
        decoration: BoxDecoration(color: DesktopLook.fill(tone), borderRadius: PointerDensity.rowRadius),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(DesktopLook.textIndent, 6, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(l10n.nodesNotConnectedNote, style: TextStyle(fontSize: 12, height: 1.4, color: tone.ink)),
              ),
              const SizedBox(width: 10),
              Capsule(
                key: const ValueKey('proxies-connect'),
                size: CapsuleSize.header,
                grow: false,
                color: tone.sel,
                onTap: () => requestConnect(context),
                child: CapsuleLabel(l10n.actionConnect, size: CapsuleSize.header, color: tone.onSel),
              ),
            ],
          ),
        ),
      ),
    ));
  }

  Widget _buildNoGroups({required bool hasProfile, required bool connected}) {
    final l10n = S.of(context);
    // 鼠标操作的平台、还没有订阅：说这一页是做什么的，给一颗去添加订阅的键（和主页、订阅页同一颗）
    if (!hasProfile && _dense) {
      return EmptyAction(
        title: l10n.nodesNeedSubscription,
        tip: l10n.nodesNeedSubscriptionTip,
        actionKey: const ValueKey('proxies-add-subscription'),
        actionLabel: l10n.addSubscription,
        onAction: () => GoRouter.maybeOf(context)?.push(AppRouter.editSub),
        bottomInset: barClearanceOf(context) + 40,
      );
    }
    if (!hasProfile) return _buildOffline(title: l10n.noProxies, tip: l10n.noProxiesTip);
    if (connected) return _buildOffline(title: l10n.noProxies);
    return _buildOffline();
  }

  /// 没有代理组时页面中间的两行字。不给 [title] 时是「连接后才能看到节点」加电源键的提示。
  Widget _buildOffline({String? title, String? tip}) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, barClearanceOf(context) + 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title ?? l10n.connectToSeeProxies,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tone.ink,
            ),
          ),
          const SizedBox(height: 4),
          // 「右下角的电源键」只在手机主框架里成立
          if (title != null ? tip != null : MobileShellScope.has(context))
            Text(
              title != null ? tip! : l10n.tapPowerHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: tone.mut),
            ),
        ],
      ),
    );
  }

  /// 顶上一排代理组：选中的是深蓝胶囊，换组时胶囊滑过去。
  Widget _buildGroupTabs(ProxiesState state, TabController controller) {
    return SizedBox(
      key: const ValueKey('proxies-group-tabs'),
      // 系统字号调大时跟着长高，不裁字
      // （只加字长高的那一点：整条按比例放大的话，和下面节点之间的空越来越大）
      height: _dense
          ? deskExtent(context, PointerDensity.row)
          : 48 + math.max(0, (MediaQuery.textScalerOf(context).scale(AppType.s13) - AppType.s13) * 1.3),
      child: EdgeFade(
        // 还能往哪一头滚，哪一头渐隐：最边上的一项不被一刀切掉
        child: SingleChildScrollView(
        controller: _tabsScroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: SlideStrip(
          count: state.groups.length,
          selected: controller.index.clamp(0, state.groups.length - 1),
          gap: 2,
          minTouchHeight: _dense ? PointerDensity.control : 48,
          onSelect: controller.animateTo,
          labelOf: (i) => state.groups[i].tag,
          itemBuilder: (context, i, selected) {
            final label = CjkLift(
              text: state.groups[i].tag,
              fontSize: AppType.s13,
              child: Text(
                state.groups[i].tag,
                key: i < _tabKeys.length ? _tabKeys[i] : null,
                maxLines: 1,
                style: const TextStyle(fontSize: AppType.s13),
              ),
            );
            return _dense
                ? SegmentCell(child: label)
                : Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9), child: label);
          },
        ),
      ),
      ),
    );
  }

  /// [_tabController] 的每一格是哪个代理组。
  List<String> _tabTags = const [];

  /// 代理组随订阅动态变化，DefaultTabController 无法处理 length 变化，手动同步。
  /// 正在看的组按名字留住：前面多了、少了别的组，看的还是它。它没有了就留在原来的第几个上。
  void _syncTabController(List<ClientGroup> groups) {
    final old = _tabController;
    if (groups.isEmpty) {
      old?.dispose();
      _tabController = null;
      return;
    }
    final length = groups.length;
    final kept = old == null ? 0 : groups.indexWhere((g) => g.tag == _tabTags[old.index]);
    _tabTags = [for (final group in groups) group.tag];
    if (old != null && old.length == length && (kept < 0 || kept == old.index)) return;
    _tabKeys = List.generate(length, (_) => GlobalKey());
    _railKeys = List.generate(length, (_) => GlobalKey());
    old?.dispose();
    _tabController = TabController(
      length: length,
      vsync: this,
      initialIndex: kept < 0 ? old!.index.clamp(0, length - 1) : kept,
    )..addListener(_onTabChanged);
    if (old != null) _revealGroupNextFrame();
    // 页面第一次建好时，主页可能已经带了要打开的代理组
    // 嵌入的那一份不接这个请求（它是给完整的节点页的）
    if (!widget.embedded) WidgetsBinding.instance.addPostFrameCallback((_) => _applyFocus());
  }

  /// 构建单个分组页：选中链路（读数）+ 节点列表
  Widget _buildGroupPage(ProxiesState state, ClientGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 平板上嵌在主页里时不留：第一块要和旁边那一栏的第一块对齐
        // 电脑上和上面的代理组标签隔开 8
        if (_dense || !widget.embedded) SizedBox(height: _dense ? 8 : 2),
        // 自动选节点的分组：先说清楚，不等人点了才知道
        if (!group.selectable)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            child: Shake(
              signal: _autoGroupNudge,
              child: Text(
                S.of(context).autoGroupHint,
                key: const ValueKey('auto-group-note'),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTone.of(context).mut),
              ),
            ),
          ),
        // 换节点时深蓝从旧的一块滑到新的一块（自动选节点的分组换了节点也一样）
        Expanded(
          // key 带组名：同一个位置换成另一个组时是一个新的范围，不会从旧组的选中项滑到新组的
          child: SelectionSlide(
            key: ValueKey('slide-${group.tag}'),
            selectedId: group.selected,
            child: NodeListScope(
              // 换了订阅、换了搜索词是另一份列表：从头看起
              id: (
                'proxies',
                widget.embedded,
                context.read<ProfileCubit>().state.profileId,
                group.tag,
                _searchRun,
              ),
              builder: (scroll) => _buildGroupItemsView(group, scroll),
            ),
          ),
        ),
      ],
    );
  }

  /// 递归解析选中链：若该节点本身是分组，则继续向下取分组中选中的节点。
  /// 返回 (tag 链, 最终节点)，链末位为实际节点的 tag，前面是途经的嵌套分组 tag
  /// 按名字查代理组、查节点的表。按列表对象缓存：每一块都要查，一组几千个节点时
  /// 不为每一块把全部节点扫一遍。同名的取第一个（和原来按顺序找的结果一样）。
  static final _groupTable = Expando<Map<String, ClientGroup>>();
  static final _itemTable = Expando<Map<String, ClientGroupItem>>();

  Map<String, ClientGroup> _groupsByTag(ProxiesState state) => _groupTable[state.groups] ??= () {
    final table = <String, ClientGroup>{};
    for (final g in state.groups) {
      table.putIfAbsent(g.tag, () => g);
    }
    return table;
  }();

  Map<String, ClientGroupItem> _itemsByTag(ProxiesState state) => _itemTable[state.groupItems] ??= () {
    final table = <String, ClientGroupItem>{};
    for (final i in state.groupItems) {
      table.putIfAbsent(i.tag, () => i);
    }
    return table;
  }();

  (List<String>, ClientGroupItem?) _resolveSelectedItem(
    ProxiesState state,
    String tag,
    Set<String> visited,
  ) {
    final nestedGroup = _groupsByTag(state)[tag];
    // 非分组 / 分组未选中 / 出现环（如 A→B→A）：到达链末端
    if (nestedGroup == null ||
        nestedGroup.selected.isEmpty ||
        !visited.add(tag)) {
      return ([tag], _itemsByTag(state)[tag]);
    }
    final (subTags, subItem) = _resolveSelectedItem(
      state,
      nestedGroup.selected,
      visited,
    );
    return ([tag, ...subTags], subItem);
  }

  /// 分组内节点列表，按排序规则和视图模式显示双列或单列
  Widget _buildGroupItemsView(ClientGroup group, NodeListScroll scroll) {
    // 排序副本：不修改 state 原始列表，"默认"排序才能还原订阅配置顺序
    // 电脑上的主页是快速切换：只列选中的和最快的几个，完整的列表在节点页
    final allItems = _embeddedDesk ? _quickPicks(group) : _sorted(group);
    // 搜索只在桌面的工具栏里有；筛完顺序不变
    final searching = _desktop && _query.trim().isNotEmpty;
    final sortedItems = searching ? filterGroupItems(allItems, _query) : allItems;
    if (searching && sortedItems.isEmpty) {
      return Align(
        alignment: const Alignment(0, -0.6),
        child: Text(
          S.of(context).noMatchingProxies,
          style: TextStyle(fontSize: 13, color: AppTone.of(context).mut),
        ),
      );
    }
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final bottom = barClearanceOf(context);
    final tags = [for (final item in sortedItems) item.tag];
    final order = _order.turnOf(group.tag);
    // 行后面多留的宽度（见 table）
    var extraEnd = 0.0;
    // 系统字号放大后双列放不下节点名，退回单列
    Widget list() {
      // 嵌在主页里的：代理组和节点分成两段，各有一个小标题（组在前）。混在一起时两种行只差一个
      // 小方块，要换节点的人得先自己分清哪些不是节点。只有一种时不分段
      final groups = sortedItems.where((i) => _isGroupType(i.type)).toList();
      final sectioned = widget.embedded && _dense && groups.isNotEmpty && groups.length < sortedItems.length;
      if (sectioned) {
        final nodes = sortedItems.where((i) => !_isGroupType(i.type)).toList();
        final l10n = S.of(context);
        final entries = <Object>[
          (const ValueKey('proxies-section-groups'), l10n.proxyGroup),
          ...groups,
          (const ValueKey('proxies-section-nodes'), l10n.nodesSection),
          ...nodes,
        ];
        final caption = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTone.of(context).mut);
        return ListView.separated(
          controller: scroll.arrange(
            layout: ('sectioned', scale),
            tags: [for (final entry in entries) entry is ClientGroupItem ? entry.tag : null],
            step: 2,
            order: order,
          ),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14 + extraEnd, bottom),
          itemCount: entries.length,
          separatorBuilder: (context, index) => SizedBox(height: PointerDensity.gap),
          itemBuilder: (context, index) => switch (entries[index]) {
            (final ValueKey<String> key, final String text) => Padding(
              // 第二段的标题上面多留一些：两段分得开
              padding: EdgeInsetsDirectional.fromSTEB(10, index == 0 ? 2 : 12, 10, 4),
              // 每一行的读屏名称里不带这个标题：标题自己是一个标题节点
              child: Semantics(header: true, child: Text(text, key: key, style: caption)),
            ),
            final ClientGroupItem item => _buildItem(group, item, PointerDensity.rowRadius),
            _ => const SizedBox.shrink(),
          },
        );
      }
      // 鼠标操作的平台上每一行一样高（[ProxyTile.denseHeight]）：连同下面的空隙写明行高，一次跳很远时
      // 不用把中间的行都排一遍。触控的行高矮不一（名字长的折成两行），照旧一行一行排
      if (_dense) {
        final gap = PointerDensity.gap;
        final extent = ProxyTile.denseHeight(context, PointerDensity.row) + gap;
        return ListView.builder(
          controller: scroll.arrange(layout: (1, extent), tags: tags, order: order),
          physics: const AlwaysScrollableScrollPhysics(),
          // 最后一行下面也带着空隙：从底边里扣掉
          padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14 + extraEnd, bottom - gap),
          itemCount: sortedItems.length,
          itemExtent: extent,
          itemBuilder: (context, index) => Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: _buildItem(group, sortedItems[index], PointerDensity.rowRadius),
          ),
        );
      }
      return ListView.separated(
        controller: scroll.arrange(layout: (1, scale), tags: tags, step: 2, order: order),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.fromSTEB(14, 0, 14 + extraEnd, bottom),
        itemCount: sortedItems.length,
        separatorBuilder: (context, index) => const SizedBox(height: Tiles.gap),
        itemBuilder: (context, index) => _buildItem(
          group,
          sortedItems[index],
          tileRadius(index: index, count: sortedItems.length),
        ),
      );
    }

    // 鼠标操作的平台的单列是一张表：上面一行列头（列头下面不画线）。多列退回单列时也一样
    Widget table() {
      if (!_dense) {
        return LayoutBuilder(
          builder: (context, box) {
            extraEnd = math.max(0.0, box.maxWidth - _tableMaxWidth);
            return list();
          },
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 列表左右各 14，每一行里左右各 10：和行里判断写不写类型用同一个宽度
          // 嵌在主页里的没有列头：名字、类型、延迟一眼认得出，再加一行列头只是多一层字
          if (widget.embedded)
            const SizedBox(height: 6)
          else
            LayoutBuilder(
              builder: (context, box) => _buildColumnHeader(box.maxWidth - 48),
            ),
          Expanded(child: BottomFade.onMac(child: list())),
        ],
      );
    }

    if (_embeddedDesk || SettingsStorage().proxiesViewMode == 0) {
      return LayoutBuilder(
        builder: (context, constraints) {
          if (_embeddedDesk && constraints.maxWidth <= DesktopLook.tableMaxWidth) return table();
          // 手机上两列；宽窗口（桌面）按宽度多排几列
          final (columns, columnWidth) = proxiesColumnsFor(constraints.maxWidth, dense: _dense);
          // 系统字号放大后列里放不下节点名，退回单列（按这一列实际多宽算，不只看字号）
          if (!proxiesUseGrid(textScale: scale, columnWidth: columnWidth, desktop: _dense)) return table();
          return BottomFade.onMac(
            child: GridView.builder(
              controller: scroll.arrange(layout: (columns, scale), tags: tags, order: order),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(14, 0, 14, bottom),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                // 行高固定，不随宽度比例变：大字号下文字不会被裁
                mainAxisExtent: _dense ? deskExtent(context, PointerDensity.cell) : 48 * scale.clamp(1.0, 1.6),
                crossAxisSpacing: _dense ? PointerDensity.gap : Tiles.gap,
                mainAxisSpacing: _dense ? PointerDensity.gap : Tiles.gap,
              ),
              itemCount: sortedItems.length,
              itemBuilder: (context, index) => _buildItem(
                group,
                sortedItems[index],
                _dense
                    ? PointerDensity.rowRadius
                    : tileRadius(
                        index: index,
                        count: sortedItems.length,
                        columns: columns,
                      ),
                compact: true,
              ),
            ),
          );
        },
      );
    }
    return table();
  }

  /// 单列列表的列头：名称、类型、延迟，和下面每一行的三列对齐。[width] 是一行里面多宽。
  Widget _buildColumnHeader(double width) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 电脑上的汉字只用常规和粗体两档：列头是说明，用常规
    final style = TextStyle(fontSize: 11, fontWeight: _dense ? FontWeight.w400 : FontWeight.w600, color: tone.mut);
    return ExcludeSemantics(
      // 每一行的读屏名称已经是「名字，延迟」：列头只给看的人
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Row(
                children: [
                  Expanded(child: Text(l10n.colName, style: style)),
                  if (width >= 420) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: ProxyTile.typeWidth(width, scaledExtent(context, 1)),
                      child: Text(l10n.colType, style: style),
                    ),
                  ],
                  const SizedBox(width: 8),
                  SizedBox(
                    width: LatencySignal.width + ProxyTile.signalGap + scaledExtent(context, ProxyTile.latencyWidth),
                    child: Text(l10n.colLatency, textAlign: TextAlign.end, style: style),
                  ),
                  const SizedBox(width: ProxyTile.openWidth),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 每个代理组里重名的主行（「|」前面的部分）。按节点列表对象缓存：一组几千个节点时，
  /// 不为每一块重新扫一遍。
  static final _sharedPrimaryCache = Expando<Set<String>>();

  Set<String> _sharedPrimaries(ClientGroup group) {
    final items = group.items;
    if (items == null) return const {};
    return _sharedPrimaryCache[items] ??= () {
      final seen = <String>{};
      final shared = <String>{};
      for (final i in items) {
        final primary = splitNodeName(i.tag).primary;
        if (!seen.add(primary)) shared.add(primary);
      }
      return shared;
    }();
  }

  /// 鼠标操作的平台、没连接：这一行是不是连上以后会用的那个节点（主页写的「连接后使用」，
  /// 上次用的代理组里上次用的节点）。上次是直连模式时不标：连上以后不经过节点。
  bool _willUse(ClientGroup group, ClientGroupItem item) {
    if (!_dense || widget.embedded || _connected) return false;
    final last = SettingsStorage.instance.lastUsedFor(context.read<ProfileCubit>().state.profileId);
    if (last == null || last.mode?.toLowerCase() == ClashMode.direct.toLowerCase()) return false;
    return last.group == group.tag && last.node == item.tag;
  }

  /// 代理组这一项现在用的是哪个节点（[_resolveSelectedItem] 的结果）。没有选中、绕成了环：不知道。
  static String? _nowUsing(List<String> chain, ClientGroupItem? item) =>
      chain.length < 2 || (item != null && _isGroupType(item.type)) ? null : chain.last;

  /// 右键菜单开着的那一行（组名/节点名）。
  String? _menuOn;

  /// 这个组选中的是另一个组时，最后落到的节点名；选中的本来就是节点时没有。
  String? _landing(ProxiesState state, ClientGroup group) {
    final (chain, item) = _resolveSelectedItem(state, group.selected, {});
    // 链的末端仍是一个组（里层的组没有选中项，或者配置里有环）：没有落到节点
    final landed = item != null && item.type != OutboundType.selector && item.type != OutboundType.urltest;
    return chain.length >= 2 && landed ? chain.last : null;
  }

  Widget _buildItem(
    ClientGroup group,
    ClientGroupItem item,
    BorderRadius radius, {
    bool compact = false,
  }) {
    return SelectionReveal(
      id: item.tag,
      // 状态跟着节点走，不跟着位置走：按延迟重新排序后不会在新旧两个位置各铺一次
      key: ValueKey('${group.tag}/${item.tag}'),
      selected: group.selected == item.tag,
      // 鼠标的尺寸下没选中的行没有底色：取消选中时直接换
      instantOff: _dense,
      builder: (context, selected) {
        // 「落到哪个节点」只写在真正选中的那一块上：深蓝滑过别的块时，那一块只是换颜色
        final chosen = selected && group.selected == item.tag;
        final state = context.read<ProxiesCubit>().state;
        // 这一项是分组时它最后落到哪个节点。延迟每一块都要用（选没选中都一样）；
        // 「→ 落点」只写在选中的那一块上
        final (chain, finalItem) = _resolveSelectedItem(state, item.tag, {});
        // 这一项本身是分组、自己没有测速记录时，延迟用它最后落到的那个节点的
        final shown = latencyShownFor(item, chain.length < 2 ? null : finalItem);
        // 测过但失败了，写「超时」（见 LatencyVerdicts）：逐个测速时这个节点（分组的话是它
        // 最后落到的节点）测不通，或者发起过整组测速、内核的超时过了还没有结果。测不通时
        // 内核可能还留着上一次的延迟，不用它
        final timedOut = latencyVerdicts.timedOut(
          group.tag,
          urlTestTime: shown.time,
          // 用链的末位，不用 finalItem：直连出站不在节点表里，finalItem 是空的
          node: chain.last,
        );
        final isGroup = _isGroupType(item.type);
        // 右键菜单：复制名称（左键是选节点）。只在桌面上有
        final menu = [
          if (_desktop) ContextMenuItem(label: S.of(context).copyName, onSelected: () => copyText(context, item.tag)),
        ];
        return ContextMenuRegion(
          items: menu,
          onOpenChanged: (open) {
            if (mounted) setState(() => _menuOn = open ? '${group.tag}/${item.tag}' : null);
          },
          child: ProxyTile(
        name: item.tag,
        customSemanticsActions: contextMenuSemanticsActions(menu),
        delay: timedOut ? 0 : shown.delay,
        tested: timedOut || shown.time != 0,
        selected: selected,
        // 电脑上嵌在主页里的不写「→ 落点」：上面的状态带已经写了是哪个节点、经哪个组选出来的
        via: chosen && chain.length >= 2 && !(widget.embedded && _dense) ? chain.last : null,
        // 嵌在主页里的：选中的是一个组时，给它落到的那个节点一个标记（列表里高亮的是组，
        // 状态带写的是节点，两者靠这个标记对上）
        inUse: widget.embedded && _dense && group.selected != item.tag && _landing(state, group) == item.tag,
        willUse: _willUse(group, item),
        compact: compact,
        dense: _dense,
        // 嵌套的代理组不写内核的术语（urltest、selector），写它现在用的是哪个节点
        type: protocolName(item.type),
        landing: _dense && isGroup ? _nowUsing(chain, finalItem) : null,
        menuOpen: _menuOn == '${group.tag}/${item.tag}',
        isGroup: _dense && isGroup,
        reserveOpen: _dense && !compact,
        openLabel: S.of(context).viewGroupNodes(item.tag),
        // 行尾的「›」：去节点页看这个组里面（点行本身是让这一组走它）
        onOpen: !(_dense && isGroup)
            ? null
            : () {
                proxiesFocusGroup.value = item.tag;
                // 嵌在主页里的：先记下要打开哪个组，再去节点页（那一页会接这个请求）
                if (widget.embedded) GoRouter.maybeOf(context)?.go(AppRouter.proxies);
              },
        showSuffix: compact && _sharedPrimaries(group).contains(splitNodeName(item.tag).primary),
        radius: radius,
        // 鼠标操作的平台上，自动选节点的组里的行标成「不能选」（鼠标移上去不变色）。仍能聚焦、
        // 能点：点了让列表上面那句「不能手动选」晃一下（见 _pick）
        inert: _dense && !group.selectable,
        onTap: () => _pick(group, item),
      ),
        );
      },
    );
  }
}

/// 排序菜单项的标签文案
String _sortLabel(BuildContext context, ProxiesSortMode mode) => switch (mode) {
  ProxiesSortMode.def => S.of(context).sortDefault,
  ProxiesSortMode.name => S.of(context).sortByName,
  ProxiesSortMode.delay => S.of(context).sortByDelay,
};

/// 出现时淡入。
class _Appear extends StatelessWidget {
  const _Appear({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
    builder: (context, t, child) => Opacity(opacity: t, child: child),
    child: child,
  );
}

/// 从 [tag] 起一路选下去最后落到哪个节点；[tag] 本身就是节点时是它自己（后一项为 null）。
(String, ClientGroupItem?) landedNodeOf(String tag, Map<String, ClientGroup> groups) {
  var last = tag;
  ClientGroupItem? landed;
  for (final seen = <String>{}; seen.add(last) && groups[last] != null;) {
    final group = groups[last]!;
    last = group.selected;
    landed = group.items?.where((i) => i.tag == last).firstOrNull;
  }
  return (last, landed);
}

/// 节点页的一块上显示谁的延迟。[finalItem] 是这一项（一个分组）最后落到的节点；这一项本身
/// 就是节点时为 null。分组这一项自己没有测速记录、最终节点有的话，用最终节点的。
({int time, int delay}) latencyShownFor(ClientGroupItem item, ClientGroupItem? finalItem) {
  if (item.urlTestTime == 0 && finalItem != null && finalItem.urlTestTime != 0) {
    return (time: finalItem.urlTestTime, delay: finalItem.urlTestDelay);
  }
  return (time: item.urlTestTime, delay: item.urlTestDelay);
}

import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart' show isDirectMode;
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 代理页：左侧组列表 + 右侧节点网格。从主屏的节点行打开，按返回键回主屏。
///
/// 与手机版（TabBar 横滑切组）不同，分组切换是纯 UI 态（[_selectedGroup]），
/// 不调内核 setGroupExpand。左边的组拿到焦点就切过去，不用按确认键。
/// 打开时右边先显示选中链路里最后一个能手动选的组（正在用的节点在自动选节点的组里时，
/// 显示把它选进来的那一组），焦点落在那一组选中的节点上：换节点就是方向键挪过去、按确认。
/// 网格上方一行写组名和项数，后面是对这一组的测速；排序方式不常改，放在设置页里。
///
/// 方向键按行列号走，不按几何猜（左右两栏、网格和测速离得近的不一定是要去的）：
/// - 组：→ 进网格，落在这一组正在用的节点上（这一组没有节点时到测速）；
/// - 节点：←→ 在一行里走（最左一列按 ← 回到正在显示的组，最右停住），↑↓ 按列走
///   （下一行短了落在最后一个；最上一行按 ↑ 到测速）；
/// - 测速：↓ 回到来的那个节点，← 回组。
/// 网格滚动时让焦点那一格上下至少露出半行，不贴着边。
///
/// 没连接（内核没在跑）、或这一组自动选节点时不能换节点：节点不带底色，打开时焦点落在左边的组上；
/// 仍能用方向键逐格看（不然首屏以外的节点遥控器看不到），按确认键不换节点，网格上面那句说明晃一下。
/// 没连接时测速拿不到焦点。
///
/// 页面露在外面时总有一个看得见、按得动的焦点：拿着焦点的项拿不了焦点或不在了（断开时的测速、
/// 节点被删掉……），
/// 焦点交给正在显示的那一组；被盖住或在后台时不抢焦点，重新露出来时再补（见 [_ProxiesPageTvState._settleFocus]）。
///
/// 左边的组和右边的节点各拼成一组拼块（节点按列拼，和手机的节点网格一样）。
///
/// 样子和手机一样：当前组、选中的节点是深蓝底；延迟的数字按快慢上色（和手机同一组分档）。
class ProxiesPageTv extends StatefulWidget {
  const ProxiesPageTv({super.key});

  @override
  State<ProxiesPageTv> createState() => _ProxiesPageTvState();
}

/// 节点网格最上面一行前面留的空：拿到焦点的格子放大时不被网格的上边切掉
const double _gridTop = TvStyle.focusGrowRoomY;

class _ProxiesPageTvState extends State<ProxiesPageTv> {
  /// 当前选中组索引（纯 UI 态，不调内核 setGroupExpand）；null 表示还没定，
  /// 第一次有分组数据时取正在用的节点所在的组
  int? _selectedGroup;

  /// 当前选中组的名字：前面的组被删掉、位置变了时按它找回来，不换成别的组
  String? _selectedTag;

  final ProxiesOrder _order = ProxiesOrder();

  /// 上一次构建时用的排序方式
  ProxiesSortMode? _sortMode;

  /// 这一页在不在前台（分支切走、被顶层页面盖住时动画开关是关的）。
  /// 只听它变、不登记依赖：登记了以后每次进出节点页都要整页重建
  late ValueListenable<TickerModeData> _front;

  @override
  void initState() {
    super.initState();
    latencyVerdicts.tick.addListener(_onLatencyVerdict);
    FocusManager.instance.addListener(_onFocusMoved);
    _front = TickerMode.getValuesNotifier(context)..addListener(_onFrontChanged);
  }

  @override
  void activate() {
    super.activate();
    // 换了位置，上面的动画开关可能换了一个
    final front = TickerMode.getValuesNotifier(context);
    if (identical(front, _front)) return;
    _front.removeListener(_onFrontChanged);
    _front = front..addListener(_onFrontChanged);
  }

  /// 回到前台：在设置页换过排序方式就按新的重排（没换时不重建），焦点交给离开前的那一项
  void _onFrontChanged() {
    if (!_front.value.enabled) return;
    if (_sortMode != null && _sortMode != SettingsStorage().proxiesSortMode) setState(() {});
    _restore = true;
    _settleAfterFrame();
  }

  /// 左边每一组的焦点：从节点网格往左回来时直接交给正在显示的那一组
  final Map<int, FocusNode> _groupNodes = {};

  /// 上一次重建时的订阅和正在用的组
  (int, String?)? _seenFor;

  /// 节点页不在前台时换了订阅，或者正在用的组变了（例如在主屏连上了）：忘掉上次看的是哪一组、
  /// 各组滚到了哪里，也让焦点管理忘掉上次离开时的那一项。再打开时和第一次打开一样，显示正在用的
  /// 节点所在的组，滚到它那一行，焦点落在它上面。节点页在前台时不动，免得正看着的组突然被换掉。
  void _forgetSelectionIfChanged(int profileId, String? liveGroup) {
    final seen = (profileId, liveGroup);
    if (seen == _seenFor) return;
    final first = _seenFor == null;
    _seenFor = seen;
    // 只读当时的值、不登记依赖：登记了以后每次进出节点页都要整页重建
    if (first || TickerMode.getValuesNotifier(context).value.enabled) return;
    _selectedGroup = null;
    _selectedTag = null;
    _revealedTag = null;
    _spot = null;
    // 各节点的焦点也换新的：新订阅里同名的节点不是原来那个
    _cardNodesGroup = null;
    _cameFrom = null;
    // 等这一帧画完再让焦点管理忘掉：这一帧里刚拆掉的部件那时已经清理完，不会去查它们的祖先
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) TvFocusScope.forgetFocusIn(context);
    });
    // 新订阅里常有同名的组，按组名留着的滚动位置要作废：换新的控制器，网格也整个重建
    // （同一个网格换控制器时会接着用原来的滚动位置）。等这一帧网格换上新的以后再释放旧的
    final old = _gridControllers.values.toList();
    _gridControllers.clear();
    _gridGeneration++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final controller in old) {
        controller.dispose();
      }
    });
  }

  /// 焦点该在哪一项：最近一次拿着焦点的那一项，离开页面、被对话框盖住时留着。
  /// null 表示没有（第一次打开、忘掉了上次的位置、分组清空过）：按第一次打开的规则落
  _Spot? _spot;

  /// 焦点要重新交给 [_spot]：焦点不在这一页里，或者 [_spot] 刚换过
  bool _restore = true;

  /// 等着把焦点交还给记着的那一项。这期间框架可能先把焦点还给以前拿过它的某个组，
  /// 那一下不切换显示的组
  bool get _restoring => _restore && _spot != null;

  /// 拿着焦点的节点在网格里换了位置，或者网格上面那句说明变了、网格跟着变高变矮：要滚到它那里
  bool _spotMoved = false;

  /// 正在等要拿焦点的那一格建出来
  bool _awaitingCard = false;

  bool _settleScheduled = false;

  _Spot? _spotOf(FocusNode? node) {
    if (node == null) return null;
    if (node == _testNode) return _testSpot;
    if (_groupNodes.containsValue(node)) return _groupSpot;
    final tag = _cardNodes.entries.firstWhereOrNull((e) => e.value == node)?.key;
    return tag == null ? null : (kind: _SpotKind.card, group: _cardNodesGroup, node: tag);
  }

  /// [spot] 现在还在、还拿得了焦点。节点断开以后仍拿得了（只是不能换），焦点留在原来的节点上
  bool _alive(_Spot spot, _GridLayout layout) => switch (spot.kind) {
    _SpotKind.group => true,
    _SpotKind.test => layout.connected,
    _SpotKind.card => spot.group == layout.groupTag && layout.tags.contains(spot.node),
  };

  /// 第一次打开的规则：焦点落在这一组正在用的节点上；不能换节点时落在组上
  _Spot _defaultSpot(_GridLayout layout) {
    final spot = (kind: _SpotKind.card, group: layout.groupTag, node: layout.selected);
    return layout.pickable && _alive(spot, layout) ? spot : _groupSpot;
  }

  /// 这一页露在外面：在前台，而且没有被对话框或别的页面盖住（每一层导航里都在最上面）
  bool get _uncovered {
    if (!TickerMode.getValuesNotifier(context).value.enabled) return false;
    BuildContext? at = context;
    while (at != null) {
      if (!(ModalRoute.isCurrentOf(at) ?? true)) return false;
      at = at.findAncestorStateOfType<NavigatorState>()?.context;
    }
    return true;
  }

  /// 焦点没有落在哪一项上：没有焦点、停在包着这一页的焦点范围上，或者还留在后台的页面里
  bool _isLost(FocusNode? primary) {
    if (primary == null || primary.parent == null) return true;
    final around = Focus.maybeOf(context, scopeOk: true, createDependency: false);
    if (around != null && (primary == around || around.ancestors.contains(primary))) return true;
    final at = primary.context;
    return at == null || !at.mounted || !TickerMode.getValuesNotifier(at).value.enabled;
  }

  /// 焦点换了地方：在这一页里就记下是哪一项；不在这一页里，回来时要交还给记着的那一项
  void _onFocusMoved() {
    if (!mounted || _awaitingCard) return;
    final primary = FocusManager.instance.primaryFocus;
    final spot = _spotOf(primary);
    if (spot == null) {
      _restore = true;
      if (_isLost(primary)) _settleFocus();
    } else if (_restoring) {
      _settleFocus();
    } else {
      _spot = spot;
      _restore = false;
    }
  }

  /// 等这一帧画完再看焦点。焦点管理（[TvFocusScope]）切换分支时也在这一帧画完时找焦点，
  /// 它登记得更早，所以以这里的为准
  void _settleAfterFrame() {
    if (_settleScheduled) return;
    _settleScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _settleScheduled = false;
      _settleFocus();
    });
  }

  /// 让焦点落在看得见、按得动的项上。记着的那一项还拿得了焦点就是它，没有动过时什么都不做；
  /// 拿不了或不在了，换成正在显示的那一组。页面没露在外面、焦点在对话框之类的地方时不抢，
  /// 等焦点回到这一页时再交（见 [_onFocusMoved]、[_onFrontChanged]）。
  void _settleFocus() {
    if (!mounted) return;
    final layout = _layout;
    if (layout == null) {
      _spot = null;
      _restore = true;
      return;
    }
    final spot = _spot;
    final primary = FocusManager.instance.primaryFocus;
    final at = _spotOf(primary);
    if (spot != null && !_alive(spot, layout)) {
      _spot = _groupSpot;
      _restore = true;
    } else if (spot?.kind == _SpotKind.card && (_spotMoved || _cardNode(spot!.node!).parent == null)) {
      _restore = true;
    } else if (at == _groupSpot && primary != _groupNode(layout.groupIndex)) {
      // 前面的组删掉了：正在显示的组挪了位置，焦点跟着它
      _restore = true;
    }
    _spotMoved = false;
    if (!_restore || (at == null && !_isLost(primary)) || !_uncovered) return;
    // 没有记着哪一项、这一页又没有放在焦点管理下面：和别的页面一样，不自己拿焦点
    if (_spot == null && context.findAncestorWidgetOfExactType<TvFocusScope>() == null) return;
    _restore = false;
    final target = _spot ??= _defaultSpot(layout);
    switch (target.kind) {
      case _SpotKind.group:
        _groupNode(layout.groupIndex).requestFocus();
        // 框架可能已经把焦点还给了这一组：再要一次焦点不会有变化，列表要在这里滚
        _revealGroup(layout.groupIndex);
      case _SpotKind.test:
        _testNode.requestFocus();
      case _SpotKind.card:
        _focusCard(layout, layout.tags.indexOf(target.node!), holdOnGroup: true);
    }
  }

  /// 左边的列表上一次为哪一组滚过。显示的组换了（第一次打开、跟着正在用的组换）就滚到它，
  /// 焦点不动；没有换时留在原来滚到的地方
  String? _revealedTag;

  /// 左边组列表的滚动
  final ScrollController _groupScroll = ScrollController();

  /// 第 [index] 组没有完整露出来时，滚动左边的列表让它完整露出来，并留出放大的那一点；
  /// 已经看得见时不滚。第一组和最后一组滚到头：再往外没有别的组了，按方向键滚不出那里的留白
  void _revealGroup(int index) {
    final object = _groupNode(index).context?.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (object == null || viewport == null || !_groupScroll.hasClients) return;
    final position = _groupScroll.position;
    // 这一组的上边贴着列表上边、下边贴着列表下边时各滚到哪里
    final top = viewport.getOffsetToReveal(object, 0).offset;
    final bottom = viewport.getOffsetToReveal(object, 1).offset;
    final double target;
    if (index == 0) {
      target = position.minScrollExtent;
    } else if (index == _groupCount - 1) {
      target = position.maxScrollExtent;
    } else if (position.pixels > top + 0.01) {
      target = top - TvStyle.focusGrowRoomY;
    } else if (position.pixels < bottom - 0.01) {
      target = bottom + TvStyle.focusGrowRoomY;
    } else {
      return;
    }
    _groupScroll.jumpTo(target.clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  FocusNode _groupNode(int index) => _groupNodes.putIfAbsent(
        index,
        () => FocusNode(debugLabel: 'tv-group-$index', onKeyEvent: (_, event) => _onGroupKey(index, event)),
      );

  /// 在不能换的节点上按了确认键：网格上面那句说明晃一下
  final Nudge _noteNudge = Nudge();

  /// 不能换节点时按了确认键。系统关了动画时晃不了，把 [note] 用提示条写出来；否则给读屏播报一句
  void _pointAtNote(String note) {
    _noteNudge.fire();
    if (MediaQuery.disableAnimationsOf(context)) {
      SnackBarUtil.show(note);
    } else {
      SemanticsService.sendAnnouncement(View.of(context), note, Directionality.of(context));
    }
  }

  /// 测速按钮的焦点
  late final FocusNode _testNode = FocusNode(debugLabel: 'tv-proxies-test', onKeyEvent: (_, event) => _onTestKey(event));

  /// 正在显示的那一组里各节点的焦点，按节点名记（方向键按行列号把焦点交给它）。
  /// 换了组以后旧的那些在下一帧释放
  final Map<String, FocusNode> _cardNodes = {};
  String? _cardNodesGroup;

  FocusNode _cardNode(String tag) => _cardNodes.putIfAbsent(tag, () => FocusNode(debugLabel: 'tv-proxy-$tag'));

  /// 上一次构建时网格的样子：方向键按它算下一格
  _GridLayout? _layout;

  /// 从网格按 ↑ 到测速时是从哪个节点上来的：按 ↓ 回到它
  String? _cameFrom;

  bool _isMove(KeyEvent event) => event is KeyDownEvent || event is KeyRepeatEvent;

  static final Set<LogicalKeyboardKey> _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  /// 左边有几组（上一次构建时）
  int _groupCount = 0;

  /// 组上按键：
  /// - ↑↓ 在组之间走，最上、最下停住（左边下面空着时按几何找会跳进网格里随便一格）；
  /// - → 进网格，落在这一组正在用的节点上（没有就第一个）；这一组没有节点时到测速，测速也按不了时停住。
  KeyEventResult _onGroupKey(int index, KeyEvent event) {
    if (!_isMove(event)) return KeyEventResult.ignored;
    final key = event.logicalKey;
    // 焦点只是在等网格里那一格建出来，下一帧就过去（见 [_focusCard]）：这一下方向键不当成在组上按的
    if (_awaitingCard && _arrows.contains(key)) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      final next = index + (key == LogicalKeyboardKey.arrowUp ? -1 : 1);
      if (next >= 0 && next < _groupCount) {
        FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
          _groupNode(next),
          alignmentPolicy: key == LogicalKeyboardKey.arrowUp
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowRight) return KeyEventResult.ignored;
    final layout = _layout;
    if (layout == null || layout.groupIndex != index) return KeyEventResult.handled;
    if (layout.tags.isNotEmpty) {
      _focusCard(layout, math.max(0, layout.tags.indexOf(layout.selected ?? '')));
    } else if (layout.connected) {
      _testNode.requestFocus();
    }
    return KeyEventResult.handled;
  }

  /// 测速上按键：↓ 回到来的那个节点（没有就正在用的、再没有就第一个），← 回组，↑ → 停住
  KeyEventResult _onTestKey(KeyEvent event) {
    if (!_isMove(event)) return KeyEventResult.ignored;
    final layout = _layout;
    if (layout == null) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _groupNode(layout.groupIndex).requestFocus();
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (layout.tags.isNotEmpty) {
        var index = layout.tags.indexOf(_cameFrom ?? '');
        if (index < 0) index = math.max(0, layout.tags.indexOf(layout.selected ?? ''));
        _focusCard(layout, index);
      }
    } else if (key != LogicalKeyboardKey.arrowUp && key != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// 网格里按方向键：按行列号找下一格
  KeyEventResult _onGridKey(KeyEvent event) {
    if (!_isMove(event)) return KeyEventResult.ignored;
    final layout = _layout;
    final focused = FocusManager.instance.primaryFocus;
    if (layout == null || focused == null) return KeyEventResult.ignored;
    final tag = _cardNodes.entries.firstWhereOrNull((e) => e.value == focused)?.key;
    final index = tag == null ? -1 : layout.tags.indexOf(tag);
    if (index < 0) return KeyEventResult.ignored;
    final columns = layout.columns;
    final count = layout.tags.length;
    final row = index ~/ columns;
    final col = index % columns;
    final lastRow = (count - 1) ~/ columns;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        if (col == 0) {
          _groupNode(layout.groupIndex).requestFocus();
        } else {
          _focusCard(layout, index - 1);
        }
      case LogicalKeyboardKey.arrowRight:
        if (col < columns - 1 && index + 1 < count) _focusCard(layout, index + 1);
      case LogicalKeyboardKey.arrowUp:
        if (row == 0) {
          // 没连接时测速按不了：停住
          if (layout.connected) {
            _cameFrom = tag;
            _testNode.requestFocus();
          }
        } else {
          _focusCard(layout, index - columns);
        }
      case LogicalKeyboardKey.arrowDown:
        // 下一行短了（最后一行没排满）：落在最后一个
        if (row < lastRow) _focusCard(layout, math.min(index + columns, count - 1));
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// 把焦点交给第 [index] 格，并滚到它上下各露出半行（第一行、最后一行贴着网格的两头）。
  /// 网格按需建：那一格还没建出来时先滚过去，等这一帧建好再交焦点；[holdOnGroup] 为真时，
  /// 等的这一帧焦点先放在正在显示的组上，不让框架把它还给别的组
  void _focusCard(_GridLayout layout, int index, {bool holdOnGroup = false}) {
    final controller = _gridControllers[layout.groupTag];
    if (controller != null && controller.hasClients) {
      final position = controller.position;
      final top = _gridTop + (index ~/ layout.columns) * (layout.cellHeight + Tiles.gap);
      final bottom = top + layout.cellHeight;
      final margin = layout.cellHeight / 2;
      var target = position.pixels;
      if (top - margin < target) target = top - margin;
      if (bottom + margin > target + position.viewportDimension) target = bottom + margin - position.viewportDimension;
      target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
      if (target != position.pixels) controller.jumpTo(target);
    }
    // 挂在焦点树上才算建好了（卡片滚出去被拆掉以后，节点的 context 还留着，但已经摘下来了）
    final node = _cardNode(layout.tags[index]);
    final spot = _spot = (kind: _SpotKind.card, group: layout.groupTag, node: layout.tags[index]);
    if (node.parent != null) {
      node.requestFocus();
      return;
    }
    _awaitingCard = true;
    if (holdOnGroup) _groupNode(layout.groupIndex).requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _awaitingCard = false;
      if (!mounted) return;
      final now = _layout;
      // 等的这一帧里页面可能被盖住、切到后台，这个节点也可能没有了：重新看一遍再交
      if (node.parent != null && now != null && _alive(spot, now) && _uncovered) {
        node.requestFocus();
        return;
      }
      // 网格没有变、滚过去了还是没建出来：不再等它
      if (node.parent == null && identical(now, layout)) _spot = _groupSpot;
      _restore = true;
      _settleFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    for (final controller in _gridControllers.values) {
      controller.dispose();
    }
    for (final node in _groupNodes.values) {
      node.dispose();
    }
    for (final node in _cardNodes.values) {
      node.dispose();
    }
    _testNode.dispose();
    _noteNudge.dispose();
    _groupScroll.dispose();
    latencyVerdicts.tick.removeListener(_onLatencyVerdict);
    FocusManager.instance.removeListener(_onFocusMoved);
    _front.removeListener(_onFrontChanged);
    super.dispose();
  }

  /// 逐个测速结束：重画一次，列表重新排序。
  void _onLatencyVerdict() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProxiesCubit>().state;
    final l10n = S.of(context);
    // 打开时显示的组：默认组一路选下去的链路里，最后一个能手动选的组（没连接时为空）。
    // 链路最后一组是自动选节点的组时，换节点要在把它选进来的那一组里换
    final liveGroup = context.select<GroupCubit, String?>((cubit) {
      final chain = cubit.state.groups;
      return (chain.lastWhereOrNull((g) => g.selectable) ?? chain.lastOrNull)?.tag;
    });
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    final profileId = context.select<ProfileCubit, int>((cubit) => cubit.state.profileId);
    // 测速结论只属于「这一次连接 + 这个订阅」：断开、重连、换订阅都清。主屏和手机也这样传，写法要一样
    latencyVerdicts.useScope((profileId, connected));
    _forgetSelectionIfChanged(profileId, liveGroup);
    _settleAfterFrame();
    if (state.groups.isEmpty) {
      // 分组回来以后：原来看的组还在就仍显示它，不在了按第一次打开时取
      _layout = null;
      _groupCount = 0;
      _selectedGroup = null;
      _revealedTag = null;
      final hasProfile = profileId > 0;
      return Scaffold(
        backgroundColor: const Color(0x00000000),
        appBar: tvAppBar(context, title: l10n.navProxies),
        body: Center(
          child: Text(
            // 有订阅时分组还在加载，留空，不写「暂无订阅」
            hasProfile ? '' : l10n.nodesNeedSubscription,
            style: TextStyle(fontSize: TvStyle.title, color: AppTone.of(context).mut),
          ),
        ),
      );
    }
    _groupCount = state.groups.length;
    // 正在看的组按名字找：前面的组删掉以后它换了位置，仍显示它
    final kept = _selectedTag == null ? -1 : state.groups.indexWhere((g) => g.tag == _selectedTag);
    if (kept >= 0) _selectedGroup = kept;
    _selectedGroup ??= math.max(
      0,
      state.groups.indexWhere((g) => g.tag == (liveGroup ?? state.singBox?.defaultGroup)),
    );
    // 订阅切换等场景下 _selectedGroup 可能越界，钳制到最后一个组
    final groupIndex = _selectedGroup = math.min(_selectedGroup!, state.groups.length - 1);
    final group = state.groups[groupIndex];
    _selectedTag = group.tag;
    if (_revealedTag != group.tag) {
      _revealedTag = group.tag;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final shown = _layout?.groupIndex;
        if (mounted && shown != null) _revealGroup(shown);
      });
    }
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: l10n.navProxies),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 248,
            child: ListView(
              controller: _groupScroll,
              // 左边和页头标题对齐；上面留出拿到焦点放大的那一点，最上面的组不被切掉；
              // 右边少留网格左边多留的那一条缝，两栏之间的距离不变
              padding: const EdgeInsets.fromLTRB(TvStyle.pageX, TvStyle.focusGrowRoomY, TvStyle.gap - Tiles.gap, TvStyle.pageBottom),
              children: [
                TvTileColumn(tiles: [
                  for (var index = 0; index < state.groups.length; index++)
                    (r) {
                      final entry = _buildGroupEntry(context, state, index, groupIndex, r);
                      // 不能换节点时（没连接、或这一组自动选节点）：默认焦点落在左边这一组上
                      final nodeMarked = connected &&
                          group.selectable &&
                          (group.items?.any((item) => item.tag == group.selected) ?? false);
                      return TvDefaultFocus(enabled: index == groupIndex && !nodeMarked, child: entry);
                    },
                ]),
              ],
            ),
          ),
          Expanded(child: _buildNodeGrid(context, state, group, groupIndex, connected: connected)),
        ],
      ),
    );
  }

  /// 左侧组列表条目：拿到焦点（或按确认、点击）就把右侧网格切到该组，当前组是深蓝底
  Widget _buildGroupEntry(BuildContext context, ProxiesState state, int index, int current, BorderRadius radius) {
    void show() {
      if (_selectedGroup == index) return;
      setState(() {
        _selectedGroup = index;
        _selectedTag = state.groups[index].tag;
      });
    }

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        // 焦点只是路过这一组、马上要交还给记着的那一项时不切换
        if (!focused || _restoring) return;
        show();
        _revealGroup(index);
      },
      child: TvListItem(
        key: ValueKey('tv-group-item-$index'),
        focusNode: _groupNode(index),
        radius: radius,
        title: Text(state.groups[index].tag, maxLines: 1, overflow: TextOverflow.ellipsis),
        // 当前组：深蓝底（和手机的分组标签一样），不另加对勾
        selected: current == index,
        onActivate: show,
      ),
    );
  }

  /// 右侧节点网格：按排序设置排列，按列拼成一组拼块；不可选组（如 urltest）的节点、
  /// 没连接时的节点只能看、不能换。能换节点时选中的节点标成默认焦点；它在下面看不见的地方时，
  /// 第一次显示就先滚到它那一行。
  Widget _buildNodeGrid(
    BuildContext context,
    ProxiesState state,
    ClientGroup group,
    int groupIndex, {
    required bool connected,
  }) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 换了组：上一组节点的焦点等这一帧把它们的卡片拆掉以后再释放，也忘掉是从哪个节点上去测速的
    if (_cardNodesGroup != group.tag) {
      final old = _cardNodes.values.toList();
      _cardNodes.clear();
      _cardNodesGroup = group.tag;
      _cameFrom = null;
      if (old.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final node in old) {
            node.dispose();
          }
        });
      }
    }
    final pickable = connected && group.selectable;
    // 排序副本：不修改 state 原始列表（同手机版）
    // 逐个测速进行中保持原来的顺序
    final sortMode = _sortMode = SettingsStorage().proxiesSortMode;
    final sortedItems = _order.sort(
      group.tag,
      group.items,
      sortMode,
      hold: latencyVerdicts.testing,
    );
    // 一格的高度跟着系统字号走：节点名两行（主行加副行）放大以后也不被裁掉
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    // 左边和上面留出格子拿到焦点放大的那一点（不超过格子之间的缝），贴边的格子不被网格的边切掉
    const padding = EdgeInsets.fromLTRB(Tiles.gap, _gridTop, TvStyle.pageX, TvStyle.pageBottom);
    // 一格最宽多少跟着系统字号走：字放大了一格也放宽（少放一列），节点名不被挤得只剩半截
    final maxCrossAxisExtent = 300.0 * textScale.clamp(1.0, 2.0);
    final mainAxisExtent = 28 + 40 * textScale;
    final selectedIndex = sortedItems.indexWhere((item) => item.tag == group.selected);
    // 现在为什么不能换节点；能换时没有这一句
    final note = !connected
        ? l10n.nodesNotConnectedNote
        : group.selectable
        ? null
        // 自动选节点的组：节点只能看、不能选，上面写一句为什么
        : l10n.autoGroupHint;
    // 直连时也写一句：选着的节点照旧高亮，不写会以为还在用它。节点仍能换
    final direct =
        connected && isDirectMode(context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode));
    final above = [if (direct) l10n.directNoProxy, ?note].join('\n');
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        // 一行放几格：每格不宽于 maxCrossAxisExtent（和 SliverGridDelegateWithMaxCrossAxisExtent 同一个算法）。
        // 列数要先算出来，每一块的圆角按它在第几行第几列定
        final columns = math.max(1, ((constraints.maxWidth - padding.horizontal) / (maxCrossAxisExtent + Tiles.gap)).ceil());
        final row = selectedIndex < 0 ? 0 : selectedIndex ~/ columns;
        final previous = _layout;
        final layout = _layout = _GridLayout(
          groupIndex: groupIndex,
          groupTag: group.tag,
          tags: [for (final item in sortedItems) item.tag],
          selected: group.selected,
          columns: columns,
          cellHeight: mainAxisExtent,
          pickable: pickable,
          connected: connected,
        );
        // 按延迟排序时测速结果会让节点换位置：拿着焦点的那一格挪到了别处（可能挪到还没建出来的地方，
        // 那一格被拆掉，焦点就丢了），焦点跟着它过去，并滚到它那里（见 [_settleFocus]）。
        // 能不能换节点、连没连接变了，上面那句说明出现、消失或换成另一句，网格的高度跟着变：
        // 焦点那一格位置没变也可能被网格的下边切掉，同样滚到它那里
        final focused = _spot?.node;
        if (focused != null &&
            previous != null &&
            previous.groupTag == layout.groupTag &&
            (layout.tags.indexOf(focused) != previous.tags.indexOf(focused) ||
                layout.pickable != previous.pickable ||
                layout.connected != previous.connected)) {
          _spotMoved = true;
        }
        final groupsByTag = {for (final g in state.groups) g.tag: g};
        return GridView.builder(
          // 每个分组一个网格、一个滚动位置：切到别的组不带着上一组的位置
          key: ValueKey('tv-proxy-grid-${group.tag}-$_gridGeneration'),
          // 选中的节点在下面时，先滚到它的上一行，让它带着上下文出现在屏幕里
          controller: _gridController(group.tag, row < 2 ? 0 : _gridTop + (row - 1) * (mainAxisExtent + Tiles.gap)),
          padding: padding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: mainAxisExtent,
            crossAxisSpacing: Tiles.gap,
            mainAxisSpacing: Tiles.gap,
          ),
          itemCount: sortedItems.length,
          itemBuilder: (context, index) => _buildNodeCard(
            context,
            group,
            sortedItems[index],
            radius: tileRadius(index: index, count: sortedItems.length, columns: columns),
            note: note,
            groups: groupsByTag,
          ),
        );
      },
    );
    final items = group.items ?? const <ClientGroupItem>[];
    final count = items.length;
    final nodeCount = items.where((i) => i.type != OutboundType.selector && i.type != OutboundType.urltest).length;
    // 网格上方一行：组名和节点数，后面是对这一组的测速（测的就是下面这些节点）。
    // 名字很长时截断的是名字，「· N 个节点」留在后面；读屏仍读成一句
    // 上面和左边那一栏让出一样多，胶囊和第一个组同高；下面的网格和第二个组同高
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(4, TvStyle.focusGrowRoomY, TvStyle.pageX, 8),
      child: Row(
        children: [
          Flexible(
            child: Semantics(
              label: groupNameWithCount(l10n, group.tag, nodes: nodeCount, total: count),
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      group.tag,
                      key: const ValueKey('tv-proxies-group-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: TvStyle.body, fontWeight: FontWeight.w700, color: tone.ink),
                    ),
                  ),
                  Text(
                    groupNameWithCount(l10n, '', nodes: nodeCount, total: count),
                    maxLines: 1,
                    style: TextStyle(fontSize: TvStyle.body, color: tone.mut),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: TvStyle.gap),
          TvChip(
            key: const ValueKey('tv-proxies-test'),
            focusNode: _testNode,
            icon: const SweepIcon(icon: CsIcons.speed),
            label: l10n.speedTestShort,
            // 没连接时测不了（测速走内核）
            onActivate: !connected
                ? null
                : () {
                    // 节点数取所有分组里不同名字的总数：嵌套分组的成员也会被测到，宁可估多
                    final nodeCount = {for (final g in state.groups) ...?g.items?.map((i) => i.tag)}.length;
                    // 上一次的整组估算撤下；这一次只有真的退回整组测速时才登记，从那一刻起算
                    latencyVerdicts.clearTested(group.tag);
                    context.read<ProxiesCubit>().testGroup(
                      groupTag: group.tag,
                      onFallback: () => latencyVerdicts.markTested(group.tag, nodeCount: nodeCount),
                    );
                    // 延迟数字先变淡、测速图标摆一下：看得见按下去了
                    markLatencyTesting();
                  },
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        if (above.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, TvStyle.pageX, 10),
            child: Shake(
              signal: _noteNudge,
              child: Text(
                above,
                style: TextStyle(fontSize: TvStyle.label, color: tone.mut),
              ),
            ),
          ),
        Expanded(
          // 网格里的方向键按行列号走（见 [_onGridKey]）
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) => _onGridKey(event),
            child: grid,
          ),
        ),
      ],
    );
  }

  /// 每个分组的网格滚动控制器：第一次显示这一组时从 [initialOffset] 开始
  final Map<String, ScrollController> _gridControllers = {};

  /// 网格作废过几次（见 [_forgetSelectionIfChanged]）：变了以后各组的网格整个重建
  int _gridGeneration = 0;

  ScrollController _gridController(String tag, double initialOffset) =>
      _gridControllers.putIfAbsent(tag, () => ScrollController(initialScrollOffset: initialOffset));

  /// 一张节点卡片：名字加延迟；正在用的节点是深蓝底，并标成默认焦点。
  /// 不能换时（没连接，或这一组自动选节点）没选中的不带底色，[note] 是为什么；能换时 [note] 为 null。
  Widget _buildNodeCard(
    BuildContext context,
    ClientGroup group,
    ClientGroupItem item, {
    required BorderRadius radius,
    required String? note,
    required Map<String, ClientGroup> groups,
  }) {
    final tone = AppTone.of(context);
    final selected = group.selected == item.tag;
    final pickable = note == null;
    // 测过但没有结果（逐个测速时测不通，或整组测速过了超时还没有结果）写「超时」
    // 这一项是分组、自己没有测速记录时，写它最后落到的那个节点的延迟
    final (last, landed) = landedNodeOf(item.tag, groups);
    final shown = latencyShownFor(item, landed);
    final timedOut = latencyVerdicts.timedOut(group.tag, urlTestTime: shown.time, node: last);
    final card = TvCard(
      key: ValueKey('tv-proxy-card-${item.tag}'),
      // 格子左右挨着格子：放大时每边多出来的不超过缝
      growRoomX: Tiles.gap,
      focusNode: _cardNode(item.tag),
      selected: selected,
      radius: radius,
      color: pickable ? null : const Color(0x00000000),
      padding: const EdgeInsets.fromLTRB(18, 10, 16, 10),
      // 不能换时也拿得到焦点（网格跟着焦点滚，才看得完），按了指给人看上面那句说明
      onActivate: pickable
          ? () => context
                .read<ProxiesCubit>()
                .selectProxy(groupTag: group.tag, outboundTag: item.tag)
          : () => _pointAtNote(note),
      child: Row(
        children: [
          Expanded(
            child: NodeLabel(
              name: item.tag,
              fontSize: TvStyle.body,
              secondaryFontSize: TvStyle.caption,
              color: selected ? tone.onSel : tone.ink,
              mutedColor: selected ? tone.onSel.withValues(alpha: 0.78) : tone.mut,
            ),
          ),
          const SizedBox(width: 10),
          LatencyText(
            delay: timedOut ? 0 : shown.delay,
            tested: timedOut || shown.time != 0,
            size: TvStyle.title,
            unitSize: 12,
            timeoutSize: TvStyle.label,
            // 一屏很多个延迟数字：测速时改颜色变淡，不给每个数字套一层透明度
            dimWithColor: true,
            onSel: selected,
          ),
        ],
      ),
    );
    return TvDefaultFocus(enabled: selected && pickable, child: card);
  }
}

/// 这一页里能拿焦点的一项：正在显示的组、测速，或者某一组里的某个节点
typedef _Spot = ({_SpotKind kind, String? group, String? node});

enum _SpotKind { group, test, card }

const _Spot _groupSpot = (kind: _SpotKind.group, group: null, node: null);
const _Spot _testSpot = (kind: _SpotKind.test, group: null, node: null);

/// 上一次构建时网格的样子：方向键按它找下一格
class _GridLayout {
  const _GridLayout({
    required this.groupIndex,
    required this.groupTag,
    required this.tags,
    required this.selected,
    required this.columns,
    required this.cellHeight,
    required this.pickable,
    required this.connected,
  });

  /// 正在显示的组：左边第几个、组名
  final int groupIndex;
  final String groupTag;

  /// 网格里的节点，按显示的先后
  final List<String> tags;

  /// 这一组正在用的节点
  final String? selected;
  final int columns;

  /// 一格的高度（不含缝）
  final double cellHeight;

  /// 能换节点（连着、这一组能手动选）
  final bool pickable;

  /// 连着（测速按得了）
  final bool connected;
}

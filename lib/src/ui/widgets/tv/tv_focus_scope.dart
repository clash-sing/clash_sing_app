import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// TV 首焦管理：进入页面自动聚焦首个可聚焦项；焦点丢失后按方向键自动恢复。
///
/// 恢复需要两个全局钩子配合，因为框架对「无焦点」的按键派发有特殊行为：
///
/// - primaryFocus 为 null（聚焦节点被移除）时，`FocusManager.handleKeyMessage`
///   会在派发前直接丢弃按键，焦点树上的任何 onKeyEvent 都收不到——只有
///   [HardwareKeyboard] 全局钩子（先于焦点系统派发）能看到；
/// - unfocus 后焦点回退到本 scope 的祖先 scope 时，按键沿「primaryFocus → 根」
///   冒泡，路径不经过本 scope 节点，且方向键会被 MaterialApp 的默认快捷键
///   （DirectionalFocusIntent）从祖先 scope 起做一次方向遍历、改写落点——
///   需要在 early handler 里恢复首焦并返回 handled 截断本次派发。
///
/// 焦点落在其他区域（对话框路由等）时不干预，仍由框架默认处理。
///
/// 内容区可以分成几块轮流显示（例如 StatefulShellRoute 的各个分支，同一时间只有一块在前台，
/// 其余的仍在树里但被关掉了动画）。[activeKey] 标出前台是哪一块：它一变，就把离开前的焦点
/// 记在旧块名下，再把焦点交给新块——去过的块回到上次离开时的那一项，没去过的块落在
/// [TvDefaultFocus] 标出的默认项上，没有标就落在第一个能聚焦的项上。
/// 判断一个节点在不在前台，看它所在子树的动画开没开（[TickerMode]）。
class TvFocusScope extends StatefulWidget {
  final Widget child;

  /// 指定首焦节点；null 时取 [TvDefaultFocus] 标出的默认项，再没有就取第一个可聚焦后代
  final FocusNode? initialFocus;

  /// 前台内容块的标识；变化时按块记住并恢复焦点。null 表示内容区只有一块
  final Object? activeKey;

  const TvFocusScope({super.key, required this.child, this.initialFocus, this.activeKey});

  /// 忘掉 [page] 这一页里记着的离开前的焦点：下次切回这一页时按默认焦点来。
  /// 页面在后台时内容整个换了（例如换了订阅），上次那一项已经不合适时用。
  static void forgetFocusIn(BuildContext page) {
    final state = page.findAncestorStateOfType<_TvFocusScopeState>();
    if (state == null) return;
    bool inside(FocusNode node) {
      // 所在的部件已经拆掉了、或者已经不在这个焦点范围里的，一并忘掉：切回去时也用不上它。
      // 先做这两样判断，不去查已经拆掉的部件的祖先
      final context = node.context;
      if (context == null || !context.mounted) return true;
      if (!node.ancestors.contains(state._scopeNode)) return true;
      if (identical(context, page)) return true;
      var found = false;
      context.visitAncestorElements((element) {
        found = identical(element, page);
        return !found;
      });
      return found;
    }

    state._lastFocus.removeWhere((_, node) => inside(node));
  }

  @override
  State<TvFocusScope> createState() => _TvFocusScopeState();
}

class _TvFocusScopeState extends State<TvFocusScope> {
  final FocusNode _scopeNode = FocusNode(debugLabel: 'tv-scope');

  /// 方向键集合：焦点丢失态下任一方向键都应恢复首焦
  /// （LogicalKeyboardKey 无常量相等性，不能用 const Set）
  static final Set<LogicalKeyboardKey> _arrowKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirst());
    HardwareKeyboard.instance.addHandler(_onGlobalArrowKey);
    FocusManager.instance.addEarlyKeyEventHandler(_onEarlyArrowKey);
  }

  @override
  void didUpdateWidget(TvFocusScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeKey == widget.activeKey) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null && primary.ancestors.contains(_scopeNode)) {
      _lastFocus[oldWidget.activeKey] = primary;
    }
    // 新块此刻还没切到前台（壳在本帧稍后才重建），等这一帧画完再找焦点
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusActive());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalArrowKey);
    FocusManager.instance.removeEarlyKeyEventHandler(_onEarlyArrowKey);
    _scopeNode.dispose();
    super.dispose();
  }

  /// 各内容块离开前的焦点，按 [TvFocusScope.activeKey] 记
  final Map<Object?, FocusNode> _lastFocus = {};

  /// 节点是否在前台内容块里：被切到后台的块和被上层页面盖住的页面都关掉了动画
  static bool _isActive(FocusNode node) {
    final context = node.context;
    return context != null && TickerMode.getValuesNotifier(context).value.enabled;
  }

  static bool _isTarget(FocusNode node) =>
      node.canRequestFocus && !node.skipTraversal && _isActive(node);

  /// 切换内容块后：回到这一块上次离开时的那一项；那一项已不在或不能聚焦时按首焦处理。
  void _focusActive() {
    if (!mounted) return;
    final last = _lastFocus[widget.activeKey];
    if (last != null && last.ancestors.contains(_scopeNode) && _isTarget(last)) {
      last.requestFocus();
      return;
    }
    _focusFirst();
  }

  /// 将焦点交给 [TvFocusScope.initialFocus]、前台的 [TvDefaultFocus] 默认项或前台首个可聚焦后代；
  /// 无可聚焦后代时不做任何事（不抛错）。
  void _focusFirst() {
    if (!mounted) return;
    final descendants = _scopeNode.descendants;
    final marked = descendants
        .whereType<_DefaultFocusMarker>()
        .where((marker) => marker.enabled && _isActive(marker))
        .expand((marker) => marker.descendants)
        .firstWhereOrNull(_isTarget);
    final target =
        widget.initialFocus ??
        marked ??
        descendants.firstWhereOrNull(_isTarget) ??
        // 兼容：前台判断找不到时（例如节点还没挂上动画开关）退回第一个能聚焦的
        descendants.firstWhereOrNull((n) => n.canRequestFocus);
    target?.requestFocus();
  }

  /// 是否为待恢复的方向键按下事件
  bool _isRestoreArrowDown(KeyEvent event) {
    return event is KeyDownEvent && _arrowKeys.contains(event.logicalKey);
  }

  /// 当前路由置顶守卫（T11）：scope 所在页面被顶层路由（日志页 / 「用手机添加订阅」页）
  /// 或对话框遮挡时不做焦点恢复，避免方向键把焦点送进不可见内容区、
  /// 后续 OK 键误激活不可见项。不在任何 ModalRoute 内时视为可见，
  /// 保持原有恢复行为。
  bool _scopeRouteCovered() {
    final route = ModalRoute.of(context);
    return route != null && !route.isCurrent;
  }

  /// 兜底一：primaryFocus 为 null 的完全丢失态。
  ///
  /// 框架随后会因 primaryFocus 仍为 null（requestFocus 仅标记、微任务后才生效）
  /// 而丢弃本次按键的焦点派发，恢复结果不会被覆盖。
  bool _onGlobalArrowKey(KeyEvent event) {
    if (!_isRestoreArrowDown(event)) return false;
    if (!mounted) return false;
    if (FocusManager.instance.primaryFocus != null) return false;
    if (_scopeRouteCovered()) return false;
    _focusFirst();
    return true;
  }

  /// 兜底二：焦点回退到本 scope 祖先（如 unfocus 后落回路由 scope）的逃逸态。
  ///
  /// 返回 handled 截断后续派发，避免同一方向键再被框架方向遍历改写落点。
  KeyEventResult _onEarlyArrowKey(KeyEvent event) {
    if (!_isRestoreArrowDown(event)) return KeyEventResult.ignored;
    if (!mounted) return KeyEventResult.ignored;
    final primary = FocusManager.instance.primaryFocus;
    // primary 为 null 时框架在本 handler 之前已丢弃事件，走不到这里；
    // 祖先之外的区域（对话框等）不干预
    if (primary == null || !_scopeNode.ancestors.contains(primary)) {
      return KeyEventResult.ignored;
    }
    // 与兜底一同因：焦点回退到根 scope 时同样可能发生在页面被遮挡期间，
    // 恢复动作同样不允许把焦点送进不可见内容区
    if (_scopeRouteCovered()) return KeyEventResult.ignored;
    _focusFirst();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // scope 自身不参与聚焦与方向遍历，仅作为内容区子树的锚点
    return Focus(
      focusNode: _scopeNode,
      canRequestFocus: false,
      child: widget.child,
    );
  }
}

/// 标出页面的默认焦点：[TvFocusScope] 进入这一页（且没有记住上次的焦点）时，
/// 焦点落在本组件下第一个能聚焦的项上。本身不能聚焦，也不进方向遍历。
///
/// 一项会在默认和不默认之间变（例如选中的节点换了）时，始终包着它、只改 [enabled]：
/// 包与不包会改变部件树的形状，里面拿着焦点的那一项会被重建，焦点就丢了。
class TvDefaultFocus extends StatefulWidget {
  final Widget child;

  /// 这一项现在是不是默认焦点
  final bool enabled;

  const TvDefaultFocus({super.key, required this.child, this.enabled = true});

  @override
  State<TvDefaultFocus> createState() => _TvDefaultFocusState();
}

class _TvDefaultFocusState extends State<TvDefaultFocus> {
  final _DefaultFocusMarker _node = _DefaultFocusMarker();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _node.enabled = widget.enabled;
    return Focus(focusNode: _node, canRequestFocus: false, skipTraversal: true, child: widget.child);
  }
}

class _DefaultFocusMarker extends FocusNode {
  _DefaultFocusMarker() : super(debugLabel: 'tv-default-focus');

  bool enabled = true;
}

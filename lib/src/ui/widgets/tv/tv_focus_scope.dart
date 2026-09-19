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
/// 焦点落在其他区域（导航 rail、对话框路由等）时不干预，仍由框架默认处理。
class TvFocusScope extends StatefulWidget {
  final Widget child;

  /// 指定首焦节点；null 时取 scope 内第一个可聚焦后代
  final FocusNode? initialFocus;

  const TvFocusScope({super.key, required this.child, this.initialFocus});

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
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalArrowKey);
    FocusManager.instance.removeEarlyKeyEventHandler(_onEarlyArrowKey);
    _scopeNode.dispose();
    super.dispose();
  }

  /// 首帧后将焦点交给 [TvFocusScope.initialFocus] 或首个可聚焦后代；
  /// 无可聚焦后代时不做任何事（不抛错）。
  void _focusFirst() {
    if (!mounted) return;
    final target =
        widget.initialFocus ??
        _scopeNode.descendants.firstWhereOrNull((n) => n.canRequestFocus);
    target?.requestFocus();
  }

  /// 是否为待恢复的方向键按下事件
  bool _isRestoreArrowDown(KeyEvent event) {
    return event is KeyDownEvent && _arrowKeys.contains(event.logicalKey);
  }

  /// 当前路由置顶守卫（T11）：scope 所在页面被顶层路由（log / Web 导入页）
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
    // 祖先之外的区域（rail / 对话框）不干预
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

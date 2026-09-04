import 'package:material_ui/material_ui.dart';

/// 一个全局服务，用于监听和广播下拉菜单（PopupRoute）的状态。
class DropdownStateService extends NavigatorObserver {
  /// 使用 ValueNotifier 来广播状态，以便UI可以监听。
  final ValueNotifier<bool> isOpen = ValueNotifier(false);

  // 一个内部标志，用于确认是我们的代码主动触发的 Popup，而不是其他意外的 Popup。
  bool _isExpectingPopup = false;

  /// 当我们打算打开一个下拉菜单时，调用此方法。
  void expectPopup() {
    _isExpectingPopup = true;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    // 只关心 PopupRoute
    if (route is PopupRoute) {
      // 将检查逻辑延迟到当前帧的末尾执行
      // 以确保 onTap 回调（调用 expectPopup()）有足够的时间先运行
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isExpectingPopup) {
          // 确认是我们预期的 Popup，更新状态
          if (!isOpen.value) {
            debugPrint('DropdownStateService: Popup opened');
            isOpen.value = true;
          }
          // 重置标志位
          _isExpectingPopup = false;
        }
      });
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    // 只关心 PopupRoute
    if (route is PopupRoute) {
      // 如果当前状态是打开，那么任何 PopupRoute 的关闭都意味着关闭。
      // 这是一个合理的简化，因为通常屏幕上只有一个下拉菜单是打开的。
      if (isOpen.value) {
        isOpen.value = false;
      }
    }
  }
}

/// 创建一个全局单例
final dropdownStateService = DropdownStateService();
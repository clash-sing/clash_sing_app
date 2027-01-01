import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopHomeRequest;
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 主窗口在最前面：主页上写着连接失败，看得到。
bool windowIsInFront() =>
    DesktopWindow.instance.isVisible && !DesktopWindow.instance.isMinimized && DesktopWindow.instance.isFocused;

/// 见 [windowIsInFront]：测试里可以换。
bool Function() windowInFront = windowIsInFront;

/// Windows：连着时内核或系统服务意外停下，窗口又不在前台，发一条系统通知：流量已经直接走网络，
/// 不说的话用户不知道。重新连上以后收掉；点它打开窗口，主页写着连接失败，能重试。
///
/// 用户自己断开、取消、从来没有连上过的都不发：只看「连上过，没有经过断开就带着失败停下」。
class StoppedNotice {
  StoppedNotice() {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'open') return;
      await TrayService.instance.showWindow();
      desktopHomeRequest.value++;
    });
  }

  static const _channel = MethodChannel(stoppedNoticeChannel);

  bool _connected = false;
  bool _shown = false;

  void dispose() => _channel.setMethodCallHandler(null);

  void onState(VpnState vpn, S l10n) {
    switch (vpn.proxyState) {
      case ProxyStarted():
        _connected = true;
        if (_shown) unawaited(_invoke('hide'));
        _shown = false;
      // 重新连接时先变成连接中，还算连着
      case ProxyStarting():
        break;
      case ProxyStopping():
        _connected = false;
      case ProxyStopped():
        final lost = _connected && vpn.failure != null;
        _connected = false;
        if (!lost || windowInFront()) return;
        _shown = true;
        unawaited(_invoke('show', {'title': l10n.stoppedNoticeTitle, 'body': l10n.stoppedNoticeText}));
    }
  }

  Future<void> _invoke(String method, [Map<String, String>? texts]) async {
    try {
      await _channel.invokeMethod<void>(method, texts);
    } catch (error) {
      AppLogger.w('系统通知没有成功: $method', tag: 'StoppedNotice', error: error);
    }
  }
}

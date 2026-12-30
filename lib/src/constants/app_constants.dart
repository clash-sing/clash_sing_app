const appMethodChannel = 'com.cs.clash_sing_app_channel';
const double desktopBreakpoint = 720.0;
final ansiEscapeRegex = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');

/// 一键导入链接（`clash://install-config` 等）从原生侧交给 Dart 的通道，见 `ImportLinkService`。
const importLinkChannel = 'com.cs.clash_sing_app/import_link';

/// 界面不在时更新订阅的系统任务用的通道，见 `background_subscription_update.dart`。
const subscriptionUpdateChannel = 'com.cs.clash_sing_app/subscription_update';

/// 点了通知上的「选节点」或「VPN 已断开」、App 已经在运行时，原生侧用来通知 Dart 的通道，见 `listenOpenProxies`。
const openProxiesChannel = 'com.cs.clash_sing_app/open_proxies';

/// Windows 的「代理已断开」通知用的通道，见 `StoppedNotice`；原生侧在 `windows/runner/stopped_notice.cpp`。
const stoppedNoticeChannel = 'com.cs.clash_sing_app/stopped_notice';

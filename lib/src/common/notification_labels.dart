import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 把安卓通知栏的文字按界面语言交给后台服务：通知由插件画，拿不到 App 的翻译。
/// 界面语言变了再写一次，服务下一次刷新通知时换上。
void syncNotificationLabels(S s) {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  CsSettingsStorage().setNotificationLabels(
    NotificationLabels(
      stop: s.actionDisconnect,
      nextNode: s.trayNextNode,
      chooseNode: s.trayChooseNode,
      switchedTo: s.switchedToNode('{node}'),
      // 和界面上显示节点名的规则一样，见 displayNodeName
      hiddenInNodeName: const ['🇹🇼'],
    ),
  );
}

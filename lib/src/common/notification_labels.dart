import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/next_node.dart';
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
      starting: s.connecting,
      started: s.connected,
      channel: s.notificationChannelName,
      direct: s.directNoProxy,
      // 要去掉的旗和 displayNodeName 相同，那边加一面时这里也要加
      hiddenInNodeName: const ['🇹🇼'],
      notNodeWords: notNodeWords,
      lostTitle: s.lostNoticeTitle,
      lostText: s.lostNoticeText,
      lostChannel: s.lostNoticeChannel,
    ),
  );
}

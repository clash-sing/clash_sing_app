import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart';

/// 窗口顶上那一条挂上去的时候登记了窗口事件的监听：撤掉时要摘下来。
void main() {
  testWidgets('Windows：挂上时登记一个窗口监听，撤掉时摘下来——撤掉的时候平台的判断已经变了也一样', (tester) async {
    final before = windowManager.listeners.length;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))));
      expect(windowManager.listeners.length, before + 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await tester.pumpWidget(const SizedBox());
    expect(windowManager.listeners.length, before, reason: '撤掉以后窗口监听应已摘下');
  });

  testWidgets('别的平台：不登记监听', (tester) async {
    final before = windowManager.listeners.length;
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: WindowCaptionBar(child: Text('内容')))));
      expect(windowManager.listeners.length, before);
      await tester.pumpWidget(const SizedBox());
      expect(windowManager.listeners.length, before);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

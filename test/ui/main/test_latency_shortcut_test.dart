import 'dart:io' show Platform;

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart' show homeTestRequest, proxiesTestRequest;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/desktop_home_rig.dart';
import 'shell_rig.dart';

/// 主框架上现在做不了的快捷键不响应。测延迟：主页上也列着节点和延迟，按了就测；看不到延迟的页上不响应。
void main() {
  setUp(SettingsStorage.mockInit);

  testWidgets('连着时：主页测主页的，节点页测节点页的，别的页不响应', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    final home = DesktopHomeRig();
    addTearDown(home.dispose);
    rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
    await rig.pump(tester, width: 1000, proxies: home.proxies);
    Future<(int, int)> press() async {
      final (home, list) = (homeTestRequest.value, proxiesTestRequest.value);
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pump();
      return (homeTestRequest.value - home, proxiesTestRequest.value - list);
    }

    expect(await press(), (1, 0));
    desktopMenuCommands.add(DesktopCommand.proxies);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(await press(), (0, 1));
    desktopMenuCommands.add(DesktopCommand.settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(await press(), (0, 0));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('连着、直连时：主页没有节点列表，不响应', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    final home = DesktopHomeRig();
    addTearDown(home.dispose);
    rig.vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'direct'),
      ),
    );
    await rig.pump(tester, width: 1000, proxies: home.proxies);
    final before = homeTestRequest.value;
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.f5), isFalse);
    expect(homeTestRequest.value, before);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('没连时：主页没有节点列表，不响应', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    final before = homeTestRequest.value;
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.f5), isFalse);
    expect(homeTestRequest.value, before);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('正在断开：连接的快捷键不响应', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1000);
    rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final held = defaultTargetPlatform == TargetPlatform.macOS || Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(held);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.enter), isFalse);
    await tester.sendKeyUpEvent(held);
  }, variant: TargetPlatformVariant.desktop());
}

import 'package:clash_sing_app/generated/app_localizations_zh.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 托盘菜单里放什么：连接 / 断开一项，连着时再加出站模式。窗口收进托盘以后，
/// 这两件最常做的事不用先把窗口叫出来。
void main() {
  final l10n = SZh();
  ClientClashMode modes(String current) =>
      ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: current);

  test('未连接、有订阅：一项「连接」，可点；没有出站模式', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.idle, hasSubscription: true, clashMode: null, l10n: l10n);
    expect((m.powerLabel, m.powerEnabled, m.powerAction), ('连接', true, TrayPowerAction.connect));
    expect(m.modes, isEmpty);
  });

  test('没有订阅：「连接」是灰的（托盘里没法去添加订阅）', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.idle, hasSubscription: false, clashMode: null, l10n: l10n);
    expect((m.powerLabel, m.powerEnabled), ('连接', false));
  });

  test('已连接：一项「断开」；出站模式三项，当前的那一项打勾', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.connected, hasSubscription: true, clashMode: modes('rule'), l10n: l10n);
    expect((m.powerLabel, m.powerEnabled, m.powerAction), ('断开', true, TrayPowerAction.disconnect));
    expect(m.modes.map((e) => (e.mode, e.label, e.checked)).toList(), [
      ('Rule', '规则', true),
      ('Direct', '直连', false),
      ('Global', '全局', false),
    ]);
  });

  test('连接中：一项「取消连接」，可点，点了是断开；不给出站模式', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.connecting, hasSubscription: true, clashMode: modes('Rule'), l10n: l10n);
    expect((m.powerLabel, m.powerEnabled, m.powerAction), ('取消连接', true, TrayPowerAction.disconnect));
    expect(m.modes, isEmpty);
  });

  test('断开中：写正在做什么，不能点；不给出站模式', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.disconnecting, hasSubscription: true, clashMode: modes('Rule'), l10n: l10n);
    expect((m.powerLabel, m.powerEnabled), ('正在断开', false));
    expect(m.modes, isEmpty);
  });

  test('繁体：同一项随状态换字时，「连线」只用一种说法', () {
    String label(ConnectionPhase phase) =>
        trayMenuModelOf(phase: phase, hasSubscription: true, clashMode: null, l10n: SZhHant()).powerLabel;
    expect([for (final phase in ConnectionPhase.values) label(phase)], everyElement(contains('連線')));
  });

  test('Windows 上次没连上：仍是「连接」，可以再试；上面写「连接失败」', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final m = trayMenuModelOf(phase: ConnectionPhase.failed, hasSubscription: true, clashMode: null, l10n: l10n);
    expect((m.powerLabel, m.powerEnabled, m.powerAction), ('连接', true, TrayPowerAction.connect));
    // 窗口收起时点的连接：再打开菜单要看得出刚才没连上，不是没点到
    expect(m.failed, '连接失败');
    for (final phase in ConnectionPhase.values.where((p) => p != ConnectionPhase.failed)) {
      final other = trayMenuModelOf(phase: phase, hasSubscription: true, clashMode: null, l10n: l10n);
      expect(other.failed, isNull, reason: '$phase');
    }
    final idle = trayMenuModelOf(phase: ConnectionPhase.idle, hasSubscription: true, clashMode: null, l10n: l10n);
    expect(m.sameMenu(idle), isFalse, reason: '菜单要跟着重建');
  });

  for (final platform in [TargetPlatform.macOS, TargetPlatform.linux]) {
    test('「连接失败」这一行只在 Windows 上有：${platform.name} 没连上时菜单和未连接时一样，原因在提示文字里', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      TrayMenuModel at(ConnectionPhase phase) =>
          trayMenuModelOf(phase: phase, hasSubscription: true, clashMode: null, l10n: l10n);
      for (final phase in ConnectionPhase.values) {
        expect(at(phase).failed, isNull, reason: '${platform.name} 的菜单不该多出「连接失败」一行：$phase');
      }
      final failed = at(ConnectionPhase.failed);
      expect(failed.sameMenu(at(ConnectionPhase.idle)), isTrue, reason: '进出失败状态不重建菜单');
      expect((failed.powerLabel, failed.powerEnabled, failed.powerAction), ('连接', true, TrayPowerAction.connect));
      expect(failed.tooltip, contains('连接失败'));
    });
  }

  test('内容一样的两份相等（状态没变时不重建原生菜单）', () {
    TrayMenuModel make() =>
        trayMenuModelOf(phase: ConnectionPhase.connected, hasSubscription: true, clashMode: modes('Rule'), l10n: l10n);
    expect(make(), make());
    expect(
      make() ==
          trayMenuModelOf(phase: ConnectionPhase.connected, hasSubscription: true, clashMode: modes('Global'), l10n: l10n),
      isFalse,
    );
  });

  test('提示文字：应用名、连没连上、什么模式；没连上时写原因的类别', () {
    expect(
      trayMenuModelOf(phase: ConnectionPhase.connected, hasSubscription: true, clashMode: modes('global'), l10n: l10n).tooltip,
      'Clash Sing · 已连接 · 全局',
    );
    expect(
      trayMenuModelOf(phase: ConnectionPhase.idle, hasSubscription: true, clashMode: null, l10n: l10n).tooltip,
      'Clash Sing · 未连接',
    );
    expect(
      trayMenuModelOf(
        phase: ConnectionPhase.failed,
        hasSubscription: true,
        clashMode: null,
        l10n: l10n,
        failure: VpnErrorKind.ruleSetDownload,
      ).tooltip,
      'Clash Sing · 规则集下载失败',
    );
  });

  test('提示文字：当前订阅的配置文件不在，写怎么办', () {
    expect(
      trayMenuModelOf(
        phase: ConnectionPhase.failed,
        hasSubscription: true,
        clashMode: null,
        l10n: l10n,
        failure: VpnErrorKind.configMissing,
      ).tooltip,
      'Clash Sing · 读不到当前订阅的配置文件，请更新这个订阅或换一个订阅',
    );
  });

  test('提示文字：连不上系统服务、启动内核时出错，都不写英文原文', () {
    String tip(VpnErrorKind kind, String reason) => trayMenuModelOf(
      phase: ConnectionPhase.failed,
      hasSubscription: true,
      clashMode: null,
      l10n: l10n,
      failure: kind,
      failureReason: reason,
    ).tooltip;
    expect(
      tip(VpnErrorKind.kernelFiles, 'kernel files not written: sing-box.exe'),
      'Clash Sing · 内核文件写不进去，现在不能连接。请检查磁盘空间和安全软件，然后重试。',
    );
    expect(tip(VpnErrorKind.serviceNotRunning, 'Helper config not found'), 'Clash Sing · 连不上系统服务。请重试，有提示时按提示安装或启动。');
    expect(
      tip(VpnErrorKind.other, 'start failed: sing-box exited: exit status 1; recent output: FATAL[0000] x'),
      'Clash Sing · 启动内核时出错，全部原因在日志里。',
    );
  });

  test('提示文字：别的失败写具体原因；太长就截短（系统对提示文字有长度上限）', () {
    String tip(String? reason) => trayMenuModelOf(
      phase: ConnectionPhase.failed,
      hasSubscription: true,
      clashMode: null,
      l10n: l10n,
      failure: VpnErrorKind.other,
      failureReason: reason,
    ).tooltip;
    expect(tip('dial tcp: i/o timeout'), 'Clash Sing · 连接失败：dial tcp: i/o timeout');
    expect(tip(null), 'Clash Sing · 连接失败');
    final long = tip('x' * 300);
    expect(long.length, lessThan(127));
    expect(long, endsWith('…'));
  });

  group('换节点那一项', () {
    TrayMenuModel make(ConnectionPhase phase, {TrayNode? node, ClientClashMode? mode}) =>
        trayMenuModelOf(phase: phase, hasSubscription: true, clashMode: mode ?? modes('Rule'), l10n: l10n, node: node);

    test('连着、有下一个节点：「下一个节点」；没有下一个：「选节点」', () {
      expect(make(ConnectionPhase.connected, node: const TrayNode(current: 'node-a', canSwitch: true)).nodeLabel, '下一个节点');
      expect(make(ConnectionPhase.connected, node: const TrayNode(current: 'node-a', canSwitch: false)).nodeLabel, '选节点');
    });

    test('直连模式不经过节点：没有这一项，也不写节点名', () {
      final m = make(ConnectionPhase.connected, node: const TrayNode(current: 'node-a', canSwitch: false), mode: modes('Direct'));
      expect((m.nodeLabel, m.currentNode), (null, null));
    });

    test('没连上时没有这一项；不给节点（别的平台）时也没有', () {
      const node = TrayNode(current: 'node-a', canSwitch: true);
      for (final phase in ConnectionPhase.values.where((p) => p != ConnectionPhase.connected)) {
        expect(make(phase, node: node).nodeLabel, isNull, reason: '$phase');
      }
      expect(make(ConnectionPhase.connected).nodeLabel, isNull);
    });

    test('提示文字最后写现在用的节点，不显示的旗去掉；直连模式不写', () {
      const node = TrayNode(current: '🇹🇼 node-a', canSwitch: true);
      expect(make(ConnectionPhase.connected, node: node).tooltip, 'Clash Sing · 已连接 · 规则 · node-a');
      expect(
        make(ConnectionPhase.connected, node: node, mode: modes('Direct')).tooltip,
        'Clash Sing · 直连中',
      );
    });

    test('节点名很长：提示文字不超过系统上限，也不切坏表情', () {
      final tip = make(ConnectionPhase.connected, node: TrayNode(current: '🚀' * 200, canSwitch: true)).tooltip;
      expect(tip.length, lessThan(127));
      expect(tip, endsWith('🚀…'));
    });

    test('能直接换时，菜单里写现在用的节点；提示文字要停在图标上才看得到', () {
      String? current(String name, {bool canSwitch = true, ClientClashMode? mode}) =>
          make(ConnectionPhase.connected, node: TrayNode(current: name, canSwitch: canSwitch), mode: mode).currentNode;
      expect(current('🇹🇼 node-a'), '当前使用 node-a');
      expect(current('node-a', canSwitch: false), isNull);
      // Windows 菜单里单个 & 是快捷键标记，不显示出来
      expect(current('a & b'), '当前使用 a && b');
      final long = current('🚀' * 200)!;
      expect(long.characters.length, lessThanOrEqualTo(40 + '当前使用 '.length));
      expect(long, endsWith('🚀…'));
    });

    test('换了节点：菜单跟着换；用自动选择时节点自己变，菜单不重建', () {
      TrayMenuModel at(String name, {required bool canSwitch}) =>
          make(ConnectionPhase.connected, node: TrayNode(current: name, canSwitch: canSwitch));
      expect(at('node-a', canSwitch: true).sameMenu(at('node-b', canSwitch: true)), isFalse);
      final auto = at('node-a', canSwitch: false);
      expect(auto == at('node-b', canSwitch: false), isFalse);
      expect(auto.sameMenu(at('node-b', canSwitch: false)), isTrue);
      expect(auto.sameMenu(at('node-a', canSwitch: true)), isFalse);
    });
  });

  test('图标：只有连上了才算已连接；没连、连接中、断开中、没连上都不算', () {
    for (final phase in ConnectionPhase.values) {
      final m = trayMenuModelOf(phase: phase, hasSubscription: true, clashMode: null, l10n: l10n);
      expect(m.connected, phase == ConnectionPhase.connected, reason: '$phase');
    }
  });
}

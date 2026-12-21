import 'package:clash_sing_app/generated/app_localizations_zh.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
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

  test('上次没连上：仍是「连接」，可以再试', () {
    final m = trayMenuModelOf(phase: ConnectionPhase.failed, hasSubscription: true, clashMode: null, l10n: l10n);
    expect((m.powerLabel, m.powerEnabled, m.powerAction), ('连接', true, TrayPowerAction.connect));
  });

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
      'Clash Sing · 找不到当前订阅的配置文件，请重新添加订阅或换一个订阅',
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
    expect(tip('bind: address already in use'), 'Clash Sing · 连接失败：bind: address already in use');
    expect(tip(null), 'Clash Sing · 连接失败');
    final long = tip('x' * 300);
    expect(long.length, lessThan(127));
    expect(long, endsWith('…'));
  });
}

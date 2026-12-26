import 'dart:io';

import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tray_manager/tray_manager.dart';

/// 菜单开着时不换菜单，等它关了再换；关上以后装的是最近一次交给托盘的那一份。
/// 另外检查造出来的菜单：各种状态下有哪几项、分隔线在哪。
void main() {
  // 每次都是新的对象：内容相同时用 same 分得出有没有重新装过
  TrayMenuModel model(String label, {bool connected = false}) => TrayMenuModel(
    connected: connected,
    powerLabel: label,
    powerEnabled: true,
    powerAction: TrayPowerAction.connect,
    modes: const [],
    tooltip: 'Clash Sing · $label',
  );

  void sync(TrayService tray, TrayMenuModel model) =>
      tray.sync(model, onPower: (_) async {}, onMode: (_) async {}, onNode: () async {});

  const opened = MenuOpenedEvent(menuId: 1);
  const closed = MenuClosedEvent(menuId: 1);

  test('菜单没开：变了立刻换，没变不重新装', () {
    final tray = TrayService.forTest();
    final first = model('连接');
    sync(tray, first);
    expect(tray.syncedModel, same(first));
    sync(tray, model('连接'));
    expect(tray.syncedModel, same(first));
    sync(tray, model('取消连接'));
    expect(tray.syncedModel, model('取消连接'));
  });

  test('菜单开着时变了：关上之前不换，关上以后换成新的', () {
    final tray = TrayService.forTest();
    sync(tray, model('连接'));
    tray.handleMenuEvent(opened);
    sync(tray, model('取消连接'));
    expect(tray.syncedModel, model('连接'));
    tray.handleMenuEvent(closed);
    expect(tray.syncedModel, model('取消连接'));
    // 换过以后菜单是关着的：再变就立刻换
    sync(tray, model('断开'));
    expect(tray.syncedModel, model('断开'));
  });

  test('菜单开着时变了又变回来：关上以后还是原来那一份', () {
    final tray = TrayService.forTest();
    final first = model('连接');
    sync(tray, first);
    tray.handleMenuEvent(opened);
    sync(tray, model('取消连接'));
    sync(tray, model('连接'));
    expect(tray.syncedModel, same(first));
    tray.handleMenuEvent(closed);
    expect(tray.syncedModel?.powerLabel, '连接', reason: '关上以后不能装上中途那份过期的菜单');
    expect(tray.syncedModel, same(first));
  });

  test('Windows 和 macOS 都要知道菜单开没开：开着时换掉，Windows 上点哪一项都没有反应', () {
    expect(TrayService.tracksMenuOpen(isWindows: true, isMacOS: false), isTrue);
    expect(TrayService.tracksMenuOpen(isWindows: false, isMacOS: true), isTrue);
    expect(TrayService.tracksMenuOpen(isWindows: false, isMacOS: false), isFalse);
  });

  group('造出来的菜单：几项的顺序和分隔线', () {
    const modes = [
      TrayModeItem(mode: 'Rule', label: '规则', checked: true),
      TrayModeItem(mode: 'Direct', label: '直连', checked: false),
    ];

    // 整份菜单从上到下的文字，分隔线写成 ---
    List<String?> menuOf({
      required String power,
      String? failed,
      String? currentNode,
      String? nodeLabel,
      List<TrayModeItem> modes = const [],
    }) {
      final tray = TrayService.forTest();
      sync(
        tray,
        TrayMenuModel(
          connected: power == '断开',
          powerLabel: power,
          powerEnabled: true,
          powerAction: power == '断开' ? TrayPowerAction.disconnect : TrayPowerAction.connect,
          failed: failed,
          currentNode: currentNode,
          nodeLabel: nodeLabel,
          modes: modes,
          tooltip: 'Clash Sing',
        ),
      );
      return [
        for (final item in tray.buildMenu().allItems) item.type == MenuItemType.separator ? '---' : item.label,
      ];
    }

    test('没连', () {
      expect(menuOf(power: '连接'), ['连接', '---', 'Show Window', '---', 'Exit']);
    });

    test('连接失败', () {
      expect(menuOf(power: '连接', failed: '连接失败'), ['连接失败', '连接', '---', 'Show Window', '---', 'Exit']);
    });

    test('自动选择：没有当前节点那一行，「断开」和「选节点」之间也有分隔线', () {
      expect(
        menuOf(power: '断开', nodeLabel: '选节点', modes: modes),
        ['断开', '---', '选节点', '---', '规则', '直连', '---', 'Show Window', '---', 'Exit'],
      );
    });

    test('直接选的节点', () {
      expect(
        menuOf(power: '断开', currentNode: '当前使用 node-a', nodeLabel: '下一个节点', modes: modes),
        ['断开', '---', '当前使用 node-a', '下一个节点', '---', '规则', '直连', '---', 'Show Window', '---', 'Exit'],
      );
    });

    test('直连：不经过节点，没有换节点那一组', () {
      const direct = [
        TrayModeItem(mode: 'Rule', label: '规则', checked: false),
        TrayModeItem(mode: 'Direct', label: '直连', checked: true),
      ];
      expect(
        menuOf(power: '断开', modes: direct),
        ['断开', '---', '规则', '直连', '---', 'Show Window', '---', 'Exit'],
      );
    });

    test('连着但没有换节点那一组（macOS、Linux 的样子）', () {
      expect(
        menuOf(power: '断开', modes: modes),
        ['断开', '---', '规则', '直连', '---', 'Show Window', '---', 'Exit'],
      );
    });

    test('连着但没有模式列表', () {
      expect(menuOf(power: '断开'), ['断开', '---', 'Show Window', '---', 'Exit']);
      expect(
        menuOf(power: '断开', nodeLabel: '选节点'),
        ['断开', '---', '选节点', '---', 'Show Window', '---', 'Exit'],
      );
      expect(
        menuOf(power: '断开', currentNode: '当前使用 node-a', nodeLabel: '下一个节点'),
        ['断开', '---', '当前使用 node-a', '下一个节点', '---', 'Show Window', '---', 'Exit'],
      );
    });
  }, skip: Platform.isLinux ? 'Linux 上造原生菜单要有显示环境，CI 的机器没有' : false);
}

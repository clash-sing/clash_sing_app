import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tray_manager/tray_manager.dart';

/// 菜单开着时不换菜单，等它关了再换；关上以后装的是最近一次交给托盘的那一份。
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
}

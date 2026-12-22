import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import 'shell_rig.dart';

/// 桌面框架里日志页和原来那一页都留在树里：被盖住的那一份不跑动画（Ticker 停着），
/// 回来以后照常。
void main() {
  late ShellRig rig;
  late LogCubit logs;
  setUp(() {
    SettingsStorage.mockInit();
    rig = ShellRig();
    logs = LogCubit(singBox: NoopFlutterSingBox());
    DesktopLog.cubit = logs;
    sl.registerSingleton<VpnBloc>(rig.vpn);
  });
  tearDown(() async {
    await sl.reset(dispose: false);
    DesktopLog.cubit = null;
    await logs.close();
    await rig.dispose();
  });
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  bool tickersOn(WidgetTester tester, Element element) => TickerMode.valuesOf(element).enabled;

  testWidgets('打开日志：主页那一份停动画；回到主页，主页照常，日志那一份停动画', (tester) async {
    await rig.pump(tester, width: 1000);
    final home = tester.element(find.byKey(pageBodyKey));
    expect(tickersOn(tester, home), isTrue);

    await tester.tap(find.text('日志'));
    await tester.pump(const Duration(milliseconds: 400));
    final logPage = tester.element(find.byType(LogPage));
    expect(home.mounted, isTrue, reason: '主页留在树里');
    expect(tickersOn(tester, home), isFalse, reason: '日志盖住主页时主页的动画不该出帧');
    expect(tickersOn(tester, logPage), isTrue);

    await tester.tap(find.text('主页').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.element(find.byKey(pageBodyKey)), same(home), reason: '主页没有重建');
    expect(tickersOn(tester, home), isTrue);
    expect(logPage.mounted, isTrue, reason: '日志页留在树里');
    expect(tickersOn(tester, logPage), isFalse, reason: '回到主页后日志页的动画不该出帧');
  }, variant: desktop);

  testWidgets('换到别的分支：主页那一份的动画也停着（分支之间由路由的 indexedStack 管）', (tester) async {
    await rig.pump(tester, width: 1000);
    final home = tester.element(find.byKey(pageBodyKey));
    await tester.tap(find.text('订阅'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(home.mounted, isTrue);
    expect(tickersOn(tester, home), isFalse);
  }, variant: desktop);
}

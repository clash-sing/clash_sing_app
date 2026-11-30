import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

void main() {
  testWidgets('断开的那一刻内核把模式清空了：收起动画期间这一排仍然画着刚才的样子，不突然消失', (tester) async {
    final vpn = _FakeVpnBloc();
    addTearDown(vpn.close);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: ClashModeSwitch()),
        ),
      ),
    );
    vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(modes: ['Rule', 'Direct', 'Global'], currentMode: 'Rule'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mode-tiles')), findsOneWidget);

    // 断开：模式变成 null
    vpn.push(const VpnState(proxyState: ProxyStopped()));
    // 状态经流送达要过一拍：多泵两帧，确保组件已经按新状态重建过
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byKey(const ValueKey('mode-tiles')), findsOneWidget, reason: '收起动画还没走完，不能先消失');
  });

  testWidgets('从没连上过：没有模式可画，不显示', (tester) async {
    final vpn = _FakeVpnBloc();
    addTearDown(vpn.close);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: ClashModeSwitch()),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('mode-tiles')), findsNothing);
  });
}

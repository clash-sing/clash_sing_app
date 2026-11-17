import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 手机端日志页测试：已连接但还没有日志时显示说明，不留白屏。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  testWidgets('已连接但还没有日志时显示「暂无日志」', (tester) async {
    final bloc = _FixedVpnBloc(const VpnState(proxyState: ProxyStarted()));
    addTearDown(bloc.close);
    // 页面首帧后经 get_it 读 VpnBloc
    sl.registerSingleton<VpnBloc>(bloc);
    addTearDown(() => sl.unregister<VpnBloc>());
    final logCubit = LogCubit(singBox: NoopFlutterSingBox());
    addTearDown(logCubit.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: bloc),
          BlocProvider<LogCubit>.value(value: logCubit),
        ],
        child: MaterialApp(
          theme: lightTheme,
          home: const LogPageMobile(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('No logs yet'), findsOneWidget);
  });
}

class _FixedVpnBloc extends VpnBloc {
  _FixedVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;

  @override
  VpnState get state => _state;
}

import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _LogSingBox extends NoopFlutterSingBox {
  final logs = StreamController<List<ClientLog>>.broadcast();

  @override
  Stream<List<ClientLog>> get logStream => logs.stream;
}

/// 已连接（手机上没连接时日志页不显示列表）
class _StartedVpnBloc extends VpnBloc {
  _StartedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 日志页（手机、平板、桌面同一页）：停在最底下时新来的行跟着看得见；往上翻了就不拽回去。
void main() {
  setUp(SettingsStorage.mockInit);

  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('$platform：打开时在最新一行；新行来了跟着；往上翻以后不动', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        tester.view.physicalSize = const Size(800, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final box = _LogSingBox();
        addTearDown(box.logs.close);
        final vpn = _StartedVpnBloc();
        addTearDown(vpn.close);
        sl.registerSingleton<VpnBloc>(vpn);
        addTearDown(() => sl.unregister<VpnBloc>());
        final cubit = LogCubit(singBox: box);
        addTearDown(cubit.close);
        cubit.beginListening();
        var n = 0;
        Future<void> push(int count) async {
          box.logs.add([for (var i = 0; i < count; i++) ClientLog(level: 4, message: 'INFO line ${n++}')]);
          await tester.pump();
          await tester.pump();
          await tester.pump();
        }

        await push(200);
        await tester.pumpWidget(
          BlocProvider<VpnBloc>.value(
            value: vpn,
            child: MaterialApp(
              theme: lightTheme,
              locale: const Locale('zh'),
              home: LogPage(cubit: cubit),
              localizationsDelegates: S.localizationsDelegates,
              supportedLocales: S.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();
        ScrollPosition pos() => tester.state<ScrollableState>(find.byType(Scrollable).last).position;
        expect(pos().maxScrollExtent, greaterThan(0));
        expect(pos().pixels, pos().maxScrollExtent, reason: '打开时停在最新一行');

        await push(30);
        expect(pos().pixels, pos().maxScrollExtent, reason: '新行来了跟着');

        pos().jumpTo(0);
        await tester.pump();
        await push(30);
        expect(pos().pixels, 0, reason: '往上翻着看时不拽回去');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

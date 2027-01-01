import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_root.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/recording_vpn_bloc.dart';

/// 连上、断开时电视整屏换配色：平时慢慢换；系统开了「移除动画」时直接换好。
void main() {
  Future<Color Function()> pumpRoot(WidgetTester tester, RecordingVpnBloc vpn, {required bool still}) async {
    late BuildContext inner;
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: TvRoot(child: child!),
          ),
          home: Builder(
            builder: (context) {
              inner = context;
              AppTone.of(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return () => AppTone.of(inner).page;
  }

  for (final still in [true, false]) {
    testWidgets(still ? '移除动画：连上后下一帧就是新的配色' : '没有移除动画：慢慢换过去', (tester) async {
      final vpn = RecordingVpnBloc();
      addTearDown(vpn.close);
      final page = await pumpRoot(tester, vpn, still: still);
      final before = page();
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final early = page();
      await tester.pumpAndSettle();
      final after = page();
      expect(after, isNot(before), reason: '前提：连上前后底色不同');
      expect(early, still ? after : isNot(after));
    });
  }
}

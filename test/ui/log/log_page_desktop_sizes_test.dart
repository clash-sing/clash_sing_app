import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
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

class _StartedVpnBloc extends VpnBloc {
  _StartedVpnBloc() : super(singBox: NoopFlutterSingBox());

  @override
  VpnState get state => const VpnState(proxyState: ProxyStarted());
}

/// 默认窗口（内容面 624 宽、桌面的默认字号）下，日志页各处落在尺寸表的位置上。
void main() {
  setUp(SettingsStorage.mockInit);
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  const width = 624.0;

  Future<LogCubit> open(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
    tester.view.physicalSize = const Size(width, 668);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final box = _LogSingBox();
    addTearDown(box.logs.close);
    final vpn = _StartedVpnBloc();
    addTearDown(vpn.close);
    sl.registerSingleton<VpnBloc>(vpn);
    addTearDown(() => sl.unregister<VpnBloc>());
    final cubit = LogCubit(singBox: box, resident: true);
    addTearDown(cubit.close);
    cubit.beginListening();
    box.logs.add([for (var i = 0; i < 5; i++) ClientLog(level: 4, message: 'line $i;')]);
    await tester.pump();
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: appTheme(brightness, connected: false),
          locale: const Locale('zh'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(kDesktopTextScale)),
            child: child!,
          ),
          home: DesktopShellScope(child: LogPage(cubit: cubit)),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  RoundIconButton button(WidgetTester tester, String tooltip) =>
      tester.widget(find.byWidgetPredicate((w) => w is RoundIconButton && w.tooltip == tooltip));

  // 看得见的那个圆
  BoxDecoration circle(WidgetTester tester, String tooltip) =>
      tester
              .widget<Container>(
                find.descendant(
                  of: find.byWidgetPredicate((w) => w is RoundIconButton && w.tooltip == tooltip),
                  matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration),
                ),
              )
              .decoration!
          as BoxDecoration;

  testWidgets('搜索框和节点页的一样宽、一样高、在同一条线上；日志一行的字从 24 起，右边也留 24', (tester) async {
    await open(tester);
    final search = tester.getRect(find.byKey(const ValueKey('logs-search')));
    expect(search, const Rect.fromLTWH(DesktopLook.blockEdge, 54, 360, 36));
    final row = tester.getRect(find.textContaining('line 0;', findRichText: true));
    expect(row.left, DesktopLook.textEdge);
    // 一行的字能写到多宽：右边也留 24
    final width = tester.getSize(find.byKey(const ValueKey('logs-list'))).width;
    final line = tester.renderObject<RenderBox>(find.textContaining('line 0;', findRichText: true));
    expect(line.constraints.maxWidth, width - 2 * DesktopLook.textEdge);
  }, variant: desktop);

  testWidgets('在接收时，暂停键和旁边两颗一个样子，图标是实心的两条；暂停了才换成深蓝的继续键', (tester) async {
    final cubit = await open(tester);
    final l10n = S.of(tester.element(find.byType(LogPage)));
    expect(button(tester, l10n.pauseLogs).icon, CsIconsFilled.pause);
    expect(circle(tester, l10n.pauseLogs).color, circle(tester, l10n.clearLogs).color);
    expect(circle(tester, l10n.pauseLogs).color, circle(tester, l10n.logLevel).color);

    cubit.pauseListening();
    await tester.pumpAndSettle();
    final sel = AppTone.of(tester.element(find.byKey(const ValueKey('logs-list')))).sel;
    expect(button(tester, l10n.resumeLogs).icon, CsIconsFilled.playArrow);
    expect(circle(tester, l10n.resumeLogs).color, sel);
  }, variant: desktop);

  testWidgets('手机上暂停键照旧是深蓝的', (tester) async {
    await open(tester);
    final l10n = S.of(tester.element(find.byType(LogPage)));
    expect(button(tester, l10n.pauseLogs).icon, CsIcons.pause);
    expect(button(tester, l10n.pauseLogs).primary, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}

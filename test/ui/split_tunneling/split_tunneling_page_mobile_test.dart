import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/mobile/split_tunneling_page_mobile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 手机端分应用代理页测试：
/// 1. 点保存后有提示，说明已连接时要重连才生效（原先保存后没有任何反应）；
/// 2. 模式为「关闭」时用文字说明当前效果，不只是一个图标。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    const channel = MethodChannel('split_tunneling_page_test');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => <dynamic>[],
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(
      BlocProvider<SplitTunnelingCubit>(
        create: (_) => SplitTunnelingCubit(platform: channel),
        child: MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: SplitTunnelingPageMobile(),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('点保存后提示已保存，并说明已连接时要重连才生效', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.save));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Saved. If connected, disconnect and reconnect to apply.'),
      findsOneWidget,
    );
  });

  testWidgets('模式为关闭时用文字说明：全部应用都走代理', (tester) async {
    await pumpPage(tester);

    expect(find.text('All apps access the network through the proxy'), findsOneWidget);
  });
}

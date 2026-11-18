import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 添加订阅页的输入测试：链接框里是解析不了的文本时，页面不在构建时抛异常。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  tearDown(() async {
    sl.reset();
  });

  Future<void> pumpAddPage(WidgetTester tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    sl.registerSingleton<ProfileCubit>(profileCubit);

    await tester.pumpWidget(
      MaterialApp(
        home: const SubscriptionPage(profileId: null),
        locale: const Locale('zh'),
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 订阅链接输入框（按标签文字定位，不依赖控件顺序）
  Finder linkField() => find.ancestor(
    of: find.text('订阅链接'),
    matching: find.byType(TextField),
  );

  testWidgets('链接框里是解析不了的文本时页面照常显示，不在构建时抛异常', (tester) async {
    await pumpAddPage(tester);

    // scheme 里带空格：Uri.parse 会抛 FormatException（粘贴一段带说明文字的链接就是这种）
    await tester.enterText(linkField(), 'my sub: http://example.com/sub');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('订阅链接'), findsOneWidget);
  });

  testWidgets('盘符路径里的非法字符（Uri.file 抛 ArgumentError）也不在构建时崩', (tester) async {
    await pumpAddPage(tester);

    // 以盘符开头会走 Uri.file，路径里的 ? 抛 ArgumentError（不是 FormatException）
    await tester.enterText(linkField(), r'C:\sub?1.json');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('订阅链接'), findsOneWidget);
  });
}

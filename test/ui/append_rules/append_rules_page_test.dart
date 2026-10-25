import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

void main() {
  setUp(() {
    AppendRuleStorage.mockInit();
    ProfileStorage.mockInit();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 0);
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);
    // 页面级 BlocProvider 的 Cubit 构造经 get_it 取依赖（与生产接线一致）
    sl.registerSingleton<ProfileCubit>(profileCubit);
    addTearDown(() => sl.unregister<ProfileCubit>());
    sl.registerSingleton<SubscriptionItemCubit>(subscriptionItemCubit);
    addTearDown(() => sl.unregister<SubscriptionItemCubit>());

    await tester.pumpWidget(
      MaterialApp(
        home: const AppendRulesPage(),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('删除确认对话框可读取 AppendRulesCubit（overlay 上下文回归）', (
    tester,
  ) async {
    final rule = AppendRuleStorage().save(
      target: AppendRuleTarget.direct,
      config: RuleRegistry.rules[RuleRegistry.domain]!,
      value: 'example.com',
    );
    await pumpPage(tester);

    // 选中规则 → 顶部出现删除按钮
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    // 对话框内的「删除」按钮需要拿到页面级 Cubit（overlay 无法读祖先 Provider）
    await tester.tap(find.text(S.of(tester.element(find.byType(AppendRulesPage))).delete));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(AppendRuleStorage().allIndices(), isNot(contains(rule.index)));
  });
}

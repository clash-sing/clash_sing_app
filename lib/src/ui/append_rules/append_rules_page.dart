import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/append_rules_page_mobile.dart';

class AppendRulesPage extends StatelessWidget {
  const AppendRulesPage({super.key, this.profileId});

  /// 数据域：null = 全局规则页，否则为对应订阅的规则页。
  final int? profileId;

  @override
  Widget build(BuildContext context) {
    // 页面级 Cubit：进入页面时读取本域规则与订阅原始规则，退出时自动 close
    return BlocProvider(
      create: (_) => AppendRulesCubit(profileId: profileId),
      child: ResponsiveLayout(
        mobileUI: AppendRulesPageMobile(profileId: profileId),
        desktopUI: null,
      ),
    );
  }
}

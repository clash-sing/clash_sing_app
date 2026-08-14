import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/append_rules_page_mobile.dart';

class AppendRulesPage extends StatelessWidget {
  const AppendRulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: AppendRulesPageMobile(),
      desktopUI: null,
    );
  }
}

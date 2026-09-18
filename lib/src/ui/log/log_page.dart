import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart';
import 'package:clash_sing_app/src/ui/log/tv/log_page_tv.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';

class LogPage extends StatelessWidget {
  const LogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: LogPageMobile(),
      desktopUI: null,
      tvUI: LogPageTv(),
    );
  }
}

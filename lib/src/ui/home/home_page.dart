import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/home/tv/home_page_tv.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/responsive_layout.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  // @override
  // void initState() {
  //   super.initState();
  //   ref.read(profileDetailVMProvider.notifier).update();
  // }

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: HomePageMobile(),
      desktopUI: null,
      tvUI: HomePageTv(),
    );
  }
}

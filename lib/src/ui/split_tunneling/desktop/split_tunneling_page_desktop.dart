import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SplitTunnelingPageDesktop extends ConsumerStatefulWidget {
  const SplitTunnelingPageDesktop({super.key});

  @override
  ConsumerState<SplitTunnelingPageDesktop> createState() => _MyWidgetState();
}

class _MyWidgetState extends ConsumerState<SplitTunnelingPageDesktop> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).splitTunneling)),
      body: Center(child: Text('Coming soon...')),
    );
  }
}

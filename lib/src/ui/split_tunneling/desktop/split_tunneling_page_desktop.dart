import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class SplitTunnelingPageDesktop extends StatelessWidget {
  const SplitTunnelingPageDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).splitTunneling)),
      body: Center(child: Text('Coming soon...')),
    );
  }
}

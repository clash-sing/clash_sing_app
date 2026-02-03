import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GlobalSettingsPageMobile extends ConsumerStatefulWidget {
  const GlobalSettingsPageMobile({super.key});

  @override
  ConsumerState<GlobalSettingsPageMobile> createState() => _GlobalSettingsPageMobileState();
}

class _GlobalSettingsPageMobileState extends ConsumerState<GlobalSettingsPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).globalSettings),
      ),

    );
  }
}

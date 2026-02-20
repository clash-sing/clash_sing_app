import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CustomRulesPageMobile extends ConsumerStatefulWidget {
  const CustomRulesPageMobile({super.key});

  @override
  ConsumerState<CustomRulesPageMobile> createState() => _CustomRulesPageMobileState();
}

class _CustomRulesPageMobileState extends ConsumerState<CustomRulesPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).appendedRules),
      ),
      body: SingleChildScrollView(
        child: Text("Custom Rules"),
      ),
    );
  }
}

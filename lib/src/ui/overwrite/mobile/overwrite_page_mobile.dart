import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OverwritePageMobile extends ConsumerStatefulWidget {
  const OverwritePageMobile({super.key});

  @override
  ConsumerState<OverwritePageMobile> createState() => _OverwritePageMobileState();
}

class _OverwritePageMobileState extends ConsumerState<OverwritePageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).singBoxOverwrite),
      ),
    );
  }
}

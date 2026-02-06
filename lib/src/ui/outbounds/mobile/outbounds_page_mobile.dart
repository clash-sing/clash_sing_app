import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/outbounds_vm.dart';

class OutboundsPageMobile extends ConsumerStatefulWidget {
  const OutboundsPageMobile({super.key});

  @override
  ConsumerState<OutboundsPageMobile> createState() => _OutboundsPageMobileState();
}

class _OutboundsPageMobileState extends ConsumerState<OutboundsPageMobile> {
  @override
  Widget build(BuildContext context) {
    final outbounds = ref.watch(outboundsVmProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).outbounds),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AccessControlPageMobile extends ConsumerStatefulWidget {
  const AccessControlPageMobile({super.key});

  @override
  ConsumerState<AccessControlPageMobile> createState() => _AccessControlPageMobileState();
}

class _AccessControlPageMobileState extends ConsumerState<AccessControlPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Access Control')),
      body: Center(
        child: Text('Access Control'),
      ),
    );
  }
}

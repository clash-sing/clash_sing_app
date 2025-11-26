import 'package:flutter/material.dart';

class SubsPageMobile extends StatefulWidget {
  const SubsPageMobile({super.key});

  @override
  State<SubsPageMobile> createState() => _SubsPageMobileState();
}

class _SubsPageMobileState extends State<SubsPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text('订阅'),
      ),
    );
  }
}

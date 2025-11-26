import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class SubsPageMobile extends StatefulWidget {
  const SubsPageMobile({super.key});

  @override
  State<SubsPageMobile> createState() => _SubsPageMobileState();
}

class _SubsPageMobileState extends State<SubsPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        child: Column(
          children: [
          ]
        ),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () {

          },
        ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () {
            context.push(AppRouter.addSub);
          },
        ),
      ],
    );
  }
}

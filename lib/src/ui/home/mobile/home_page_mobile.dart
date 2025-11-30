import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomePageMobile extends StatefulWidget {
  const HomePageMobile({super.key});

  @override
  State<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends State<HomePageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            OutlinedButton(
              onPressed: () {
                context.push(AppRouter.addSub);
              },
              child: Text(AppRouter.addSub),
            ),
            OutlinedButton(
              onPressed: () {
                context.push(AppRouter.subs);
              },
              child: Text(AppRouter.subs),
            ),
          ],
        ),
      ),
    );
  }
}

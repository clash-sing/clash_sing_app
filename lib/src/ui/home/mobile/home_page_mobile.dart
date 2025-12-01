import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class HomePageMobile extends ConsumerStatefulWidget {
  const HomePageMobile({super.key});

  @override
  ConsumerState<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends ConsumerState<HomePageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: _buildButton(),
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
                context.go(AppRouter.subs);
              },
              child: Text(AppRouter.subs),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildButton() {
    return FloatingActionButton(
      onPressed: () {
      },
      child: const Icon(Icons.play_arrow),
    );
  }
}

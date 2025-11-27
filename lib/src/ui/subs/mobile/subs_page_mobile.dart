import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../vm/subs_vm.dart';

class SubsPageMobile extends ConsumerStatefulWidget {
  const SubsPageMobile({super.key});

  @override
  ConsumerState<SubsPageMobile> createState() => _SubsPageMobileState();
}

class _SubsPageMobileState extends ConsumerState<SubsPageMobile> {
  @override
  void initState() {
    super.initState();
    // 在组件初始化完成后触发刷新
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(subsVMProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(context),
      body: SingleChildScrollView(
        child: _buildSubs(),
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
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

  Widget _buildSubs() {
    final state = ref.watch(subsVMProvider);
    final children = state.profiles.map((profile) {
      return Card(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(profile.name),
            Text(profile.typed.lastUpdated.toString()),
          ],
        )
      );
    }).toList();
    return Column(
      children: children,
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/vm/update_subs_vm.dart';
import 'package:clash_sing_app/src/ui/subs/mobile/subscription_item.dart';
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
  bool _isRefreshing = false;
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
      title: Text(S.of(context).subscriptions),
      actions: [
        IconButton(
          icon: const Icon(Icons.sync),
          onPressed: _isRefreshing ? null : () async {
            setState(() {
              _isRefreshing = true;
            });
            await ref.read(updateSubsVMProvider.notifier).updateAllSubscribes();
            setState(() {
              _isRefreshing = false;
            });
          },
        ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () {
            context.push(AppRouter.editSub);
          },
        ),
      ],
    );
  }

  Widget _buildSubs() {
    final state = ref.watch(subsVMProvider);
    final children = state.profiles.map((profile) {
      return SubscriptionItem(profile, key: ValueKey(profile.id),);
    }).toList();
    return Column(
      children: children,
    );
  }
}

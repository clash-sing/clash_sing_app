import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../vm/outbounds_vm.dart';

class OutboundsPageMobile extends ConsumerStatefulWidget {
  const OutboundsPageMobile({super.key});

  @override
  ConsumerState<OutboundsPageMobile> createState() => _OutboundsPageMobileState();
}

class _OutboundsPageMobileState extends ConsumerState<OutboundsPageMobile> {
  @override
  Widget build(BuildContext context) {
    final OutboundsState outboundsState = ref.watch(outboundsVmProvider);

    if (outboundsState.groups.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(S.of(context).outbounds),
        ),
        body: const Center(),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            context.push(AppRouter.editSub);
          },
          child: Icon(Icons.add),
        ),
      );
    }

    return DefaultTabController(
      length: outboundsState.groups.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(S.of(context).outbounds),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: outboundsState.groups.map((group) => Tab(text: group.tag)).toList(),
          ),
        ),
        body: TabBarView(
          children: outboundsState.groups.map((group) {
            return Center(child: Text(group.tag));
          }).toList(),
        ),
      ),
    );
  }
}

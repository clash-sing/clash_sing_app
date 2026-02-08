import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import '../vm/outbounds_vm.dart';
import 'outbound_item.dart';

class OutboundsPageMobile extends ConsumerStatefulWidget {
  const OutboundsPageMobile({super.key});

  @override
  ConsumerState<OutboundsPageMobile> createState() => _OutboundsPageMobileState();
}

class _OutboundsPageMobileState extends ConsumerState<OutboundsPageMobile> with SingleTickerProviderStateMixin {
  TabController? _tabController;
  int _currentIndex = 0;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final OutboundsState outboundsState = ref.watch(outboundsVmProvider);
    if (outboundsState.groups.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(S.of(context).outbounds)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (outboundsState.groups.isNotEmpty) {
      if (_tabController == null || _tabController!.length != outboundsState.groups.length) {
        _tabController?.dispose();
        _tabController = TabController(length: outboundsState.groups.length, vsync: this);
        _tabController!.addListener(() {
          if (!_tabController!.indexIsChanging) {
            // 记录 tab 索引
            _currentIndex = _tabController!.index;
          }
        });
      }
    }


    return DefaultTabController(
      length: outboundsState.groups.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(S.of(context).outbounds),
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: outboundsState.groups.map((group) => Tab(text: group.tag)).toList(),
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: outboundsState.groups.map((group) {
            final clientGroup = outboundsState.clientGroups
                .where((clientGroup) => clientGroup.tag == group.tag)
                .firstOrNull;
            return _buildOutboundList(
              context,
              group,
              clientGroup,
              outboundsState,
            );
          }).toList(),
        ),
        floatingActionButton: outboundsState.clientGroups.isEmpty ? null : FloatingActionButton(
          onPressed: () {
            final tag = outboundsState.groups[_currentIndex].tag;
            ref.read(groupVMProvider.notifier).testGroup(tag);
          },
          child: Icon(Icons.speed,),
        ),
      ),
    );
  }

  Widget _buildOutboundList(
    BuildContext context,
    Outbound group,
    ClientGroup? clientGroup,
    OutboundsState outboundsState,
  ) {
    if (group.outbounds?.isNotEmpty != true) {
      return const Center(child: Text('No Outbounds'));
    }

    return ListView.builder(
      itemCount: group.outbounds!.length,
      padding: EdgeInsets.only(bottom: 72),
      itemBuilder: (context, index) {
        final tag = group.outbounds![index];
        final outbound = outboundsState.allOutbounds.firstWhere((outbound) => outbound.tag == tag);
        final clientGroupItem = clientGroup?.items
            ?.where((clientGroupItem) => clientGroupItem.tag == tag)
            .firstOrNull;
        final relatedGroup = outboundsState.clientGroups.where((clientGroup) => clientGroup.tag == tag).firstOrNull;
        return OutboundItem(
          outbound: outbound,
          clientGroup: clientGroup,
          clientGroupItem: clientGroupItem,
          relatedOutbound: relatedGroup?.selected,
          isSelected: clientGroup?.selected == tag,
        );
      },
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_group_vm.dart';
import 'package:clash_sing_app/src/utils/latency_color_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeOutbound extends ConsumerStatefulWidget {
  const HomeOutbound({super.key});

  @override
  ConsumerState<HomeOutbound> createState() => _HomeOutboundState();
}

class _HomeOutboundState extends ConsumerState<HomeOutbound> {
  final List<ClientGroup> _selectableGroups = [];
  String? _selectedGroup;
  @override
  void initState() {
    super.initState();
    // _init();
  }

  Future<void> _init() async {
    final SingBox? singBox = await ProfileManager().getSelectedProfile()?.singBox;
    if (singBox != null) {
      singBox.route.routeFinal;
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    // final groupState = ref.watch(homeGroupVMProvider);

    final asyncGroup = ref.watch(groupStreamProvider);
    return asyncGroup.when(
      data: (groups) {
        _selectableGroups.clear();
        _selectableGroups.addAll(groups.where((group) => group.selectable).toList());
        if (_selectableGroups.isEmpty) {
          return const SizedBox.shrink();
        }
        int expandIndex = _selectableGroups.indexWhere((group) => group.isExpand);
        if (expandIndex < 0) {
          final group = _selectableGroups.first;
          ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: group.tag, isExpand: true);
          expandIndex = 0;
        }
        if (_selectedGroup != null) {
          final index = _selectableGroups.indexWhere((group) => group.tag == _selectedGroup);
          if (index < 0) {
            _selectedGroup = _selectableGroups[expandIndex].tag;
          }
        } else {
          _selectedGroup = _selectableGroups[expandIndex].tag;
        }
        return Card(
          child: Column(
            spacing: 8.0,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildGroupDropdown(),
              _buildOutboundDropdown(),
            ],
          ),
        );
      },
      error: (error, stackTrace) {
        return const SizedBox.shrink();
      },
      loading: () {
        return const SizedBox.shrink();
      },
    );
  }

  /// 代理组下拉选框
  Widget _buildGroupDropdown() {
    final items = _selectableGroups.map((group) {
      return DropdownMenuItem<String>(
        value: group.tag,
        child: Row(
          children: [
            Expanded(child: Text(group.tag, maxLines: 1, overflow: TextOverflow.ellipsis),),
          ],
        ),
      );
    }).toList();
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _selectedGroup,
      items: items,
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
      ),
      onChanged: (String? value) async {
        if (value == _selectedGroup) {
          return;
        }
        await ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: _selectedGroup!, isExpand: false);
        await ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: value!, isExpand: true);
        _selectedGroup = value;
      },
    );
  }

  Widget _buildOutboundDropdown() {
    final appColors = Theme.of(context).extension<AppColors>()!;
    final group = _selectableGroups.firstWhere((group) => group.tag == _selectedGroup);
    final items = group.items?.map((outbound) {
      return DropdownMenuItem<String>(
        value: outbound.tag,
        child: Row(
          children: [
            Expanded(child: Text(outbound.tag, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 16),
            Container(
              constraints: const BoxConstraints(minWidth: 4 * 14.0,),
              decoration: BoxDecoration(
                color: LatencyColorUtil.getColor(outbound.urlTestDelay, appColors),
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.circular(8.0),
              ),
              alignment: Alignment.center,
              child:  Text(
                outbound.urlTestDelay == 0 ? S.of(context).testing : '${outbound.urlTestDelay}',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }).toList();
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: group.selected,
      items: items,
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
      ),
      onChanged: (String? value) {
        if (value == group.selected) {
          return;
        }
        debugPrint('HomeOutbound: setOutbound(groupTag: $_selectedGroup, outboundTag: $value)');
        ref.read(flutterSingBoxProvider).setOutbound(groupTag: _selectedGroup!, outboundTag: value!);
      },
    );
  }
}

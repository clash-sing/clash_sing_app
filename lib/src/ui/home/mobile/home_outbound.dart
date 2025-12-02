import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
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
  final List<ClientGroup> selectableGroups = [];
  String? _selectedGroup;

  @override
  Widget build(BuildContext context) {
    final asyncGroup = ref.watch(groupStreamProvider);
    return asyncGroup.when(
      data: (groups) {
        selectableGroups.clear();
        selectableGroups.addAll(groups.where((group) => group.selectable).toList());
        if (selectableGroups.isEmpty) {
          return const SizedBox.shrink();
        }
        if (_selectedGroup != null) {
          final index = selectableGroups.indexWhere((group) => group.tag == _selectedGroup);
          if (index < 0) {
            _selectedGroup = selectableGroups.first.tag;
          }
        } else {
          _selectedGroup = selectableGroups.first.tag;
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
    final items = selectableGroups.map((group) {
      return DropdownMenuItem<String>(value: group.tag, child: Text(group.tag));
    }).toList();
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: _selectedGroup,
      items: items,
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.0),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      onChanged: (value) {
        setState(() {
          _selectedGroup = value;
          // ref.read(selectedOutboundProvider.notifier).state = value;
        });
      },
    );
  }

  Widget _buildOutboundDropdown() {
    final appColors = Theme.of(context).extension<AppColors>()!;
    final group = selectableGroups.firstWhere((group) => group.tag == _selectedGroup);
    final items = group.items?.map((outbound) {
      return DropdownMenuItem<String>(
        value: outbound.tag,
        child: Row(
          children: [
            Expanded(child: Text(outbound.tag, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              constraints: const BoxConstraints(minWidth: 4 * 14.0,),
              decoration: BoxDecoration(
                color: LatencyColorUtil.getColor(outbound.urlTestDelay, appColors),
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Align(
                alignment: Alignment.center,
                heightFactor: 1.0,
                child: Text(
                  outbound.urlTestDelay == 0 ? S.of(context).testing : '${outbound.urlTestDelay}',
                  style: TextStyle(color: Colors.white),
                ),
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
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      onChanged: (value) {
        // ref.read(selectedOutboundProvider.notifier).state = value;
      },
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/dropdown_state_service.dart';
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
  final List<ClientGroup> _selectableGroups = [];
  String? _selectedGroup;
  // 用于标记是否刚刚点击了 Dropdown, 以区分其他路由事件
  bool _isDropdownTapped = false;

  @override
  Widget build(BuildContext context) {
    final asyncGroup = ref.watch(groupStreamProvider);
    return asyncGroup.when(
      data: (groups) {
        _selectableGroups.clear();
        _selectableGroups.addAll(groups.where((group) => group.selectable).toList());
        if (_selectableGroups.isEmpty) {
          return const SizedBox.shrink();
        }
        if (_selectedGroup != null) {
          final index = _selectableGroups.indexWhere((group) => group.tag == _selectedGroup);
          if (index < 0) {
            _selectedGroup = _selectableGroups.first.tag;
          }
        } else {
          _selectedGroup = _selectableGroups.first.tag;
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
        });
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
    return ValueListenableBuilder<bool>(
      valueListenable: dropdownStateService.isOpen,
      builder: (context, isOpen, child) {
        debugPrint('isOpen: $isOpen');
        final group = _selectableGroups.firstWhere((group) => group.tag == _selectedGroup);
        if (isOpen && !group.isExpand) {
          ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: _selectedGroup!, isExpand: true);
        } else if (!isOpen && group.isExpand) {
          ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: _selectedGroup!, isExpand: false);
        }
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
          onTap: () {
            // _isDropdownTapped = true;
            dropdownStateService.expectPopup();
          },
          onChanged: (String? value) {
            ref.read(flutterSingBoxProvider).setOutbound(groupTag: _selectedGroup!, outboundTag: value!);
          },
        );
      },
    );
  }
}

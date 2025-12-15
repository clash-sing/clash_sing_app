import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:clash_sing_app/src/utils/latency_color_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeOutbound extends ConsumerWidget {
  const HomeOutbound({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appColors = Theme.of(context).extension<AppColors>()!;
    final asyncState = ref.watch(groupVMProvider);
    return asyncState.when(
      data: (data) {
        final List<Widget> groups = List.empty(growable: true);
        for (int i = 0; i < data.groups.length; i++) {
          groups.add(
            _buildGroupDropdown(
              context: context,
              ref: ref,
              appColors: appColors,
              group: data.groups[i],
              groupName: i == 0 ? data.defaultGroup : null,
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          child: Card(
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 8.0, children: groups),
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

  Widget _buildGroupDropdown({
    required BuildContext context,
    required WidgetRef ref,
    required AppColors appColors,
    required ClientGroup group,
    String? groupName,
  }) {
    final List<DropdownMenuItem<String>> items = group.items!.map((item) {
      if (item.type == OutboundType.selector || item.type == OutboundType.urltest) {
        return DropdownMenuItem<String>(
          value: item.tag,
          child: Row(
            children: [
              Expanded(child: Text(item.tag, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 16),
              IconButton(
                padding: EdgeInsets.zero,
                onPressed: () {
                  ref.read(groupVMProvider.notifier).testGroup(item.tag);
                },
                icon: Icon(Icons.speed),
              ),
            ],
          ),
        );
      } else {
        return DropdownMenuItem<String>(
          enabled: group.type != OutboundType.urltest,
          value: item.tag,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  item.tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: group.type != OutboundType.urltest
                      ? null
                      : TextStyle(color: Theme.of(context).disabledColor),
                ),
              ),
              const SizedBox(width: 16),
              Container(
                constraints: const BoxConstraints(minWidth: 4 * 14.0),
                decoration: BoxDecoration(
                  color: LatencyColorUtil.getColor(item.urlTestDelay, appColors),
                  shape: BoxShape.rectangle,
                  borderRadius: BorderRadius.circular(8.0),
                ),
                alignment: Alignment.center,
                child: Text(
                  item.urlTestDelay == 0 ? S.of(context).testing : '${item.urlTestDelay}',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        );
      }
    }).toList();

    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: group.selected,
      items: items,
      decoration: InputDecoration(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
        label: groupName != null ? Text(groupName) : null,
      ),
      onChanged: (String? value) async {
        if (value != group.selected) {
          ref.read(groupVMProvider.notifier).selectOutbound(group.tag, value!);
        }
      },
    );
  }

}

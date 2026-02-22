import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/add_rule_vm.dart';

class AddRuleDialog extends ConsumerWidget {
  const AddRuleDialog({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ruleState = ref.watch(addRuleVmProvider);
    final items = RuleRegistry.rules.entries.map(
          (entry) {
        return DropdownMenuItem<RuleInputConfig>(
          value: entry.value,
          child: Text(entry.value.label),
        );
      },
    ).toList();

    return AlertDialog(
      title: Text(S.of(context).addRule),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButton<AppendRuleTarget>(
            value: ruleState.target,
            items: AppendRuleTarget.values.map((element) => DropdownMenuItem<AppendRuleTarget>(
              value:  element,
              child: Text(element.name),
            )).toList(),
            onChanged: (value) {
              ref.read(addRuleVmProvider.notifier).updateTarget(value!);
            },
          ),
          DropdownButton<RuleInputConfig>(
            value: ruleState.inputConfig,
            items: items,
            onChanged: (value) {
              ref.read(addRuleVmProvider.notifier).updateInputConfig(value!);
            },
          ),
          TextField(
            decoration: InputDecoration(
              labelText: '规则名称',
            ),
          ),
        ],
      ),
    );
  }
}

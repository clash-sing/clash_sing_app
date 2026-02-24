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
    final vm = ref.read(addRuleVmProvider.notifier);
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
      content: Form(
        key: vm.formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<AppendRuleTarget>(

              initialValue: ruleState.target,
              items: AppendRuleTarget.values.map((element) => DropdownMenuItem<AppendRuleTarget>(
                value:  element,
                child: Text(element.name),
              )).toList(),
              onChanged: (value) {
                vm.updateTarget(value!);
              },
            ),

            DropdownButtonFormField<RuleInputConfig>(
              initialValue: ruleState.inputConfig,
              items: items,
              onChanged: (RuleInputConfig? value) {
                vm.updateInputConfig(value!);
              },
            ),
            TextFormField(
              decoration: InputDecoration(
                helperText: ruleState.inputConfig?.description,
                hintText: ruleState.inputConfig?.defaultValue,
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return '请输入规则';
                }
                return null;
              },
              onSaved: (value)  {
                vm.updateRuleValue(value!);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(S.of(context).cancel),
        ),
        TextButton(
          onPressed: () {
            vm.submit();
            // Navigator.of(context).pop();
          },
          child: Text(S.of(context).ok),
        ),
      ],
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/add_rule_vm.dart';

class AddRuleDialog extends ConsumerWidget {
  const AddRuleDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.read(addRuleVmProvider.notifier);
    final ruleState = ref.watch(addRuleVmProvider);
    final items = RuleRegistry.rules.entries.map((entry) {
      return DropdownMenuItem<RuleConfig>(
        value: entry.value,
        child: Text(
          '${entry.key.toUpperCase()} (${entry.value.getLabel(context)})',
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }).toList();

    return AlertDialog(
      title: Text(S.of(context).addRule),
      content: Form(
        key: vm.formKey,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<AppendRuleTarget>(
              initialValue: ruleState.target,
              items: AppendRuleTarget.values
                  .map(
                    (element) => DropdownMenuItem<AppendRuleTarget>(
                      value: element,
                      child: Text(element.name, style: Theme.of(context).textTheme.bodySmall),
                    ),
                  )
                  .toList(),
              onChanged: (value) => vm.updateTarget(value!),
            ),
            DropdownButtonFormField<RuleConfig>(
              isExpanded: true,
              initialValue: ruleState.inputConfig,
              items: items,
              onChanged: (value) => vm.updateRuleConfig(value!),
            ),
            TextFormField(
              decoration: InputDecoration(
                helperText: ruleState.inputConfig.getDesc(context),
                hintText: ruleState.inputConfig.example,
              ),
              validator: (value) => vm.validateRuleValue(value),
              onSaved: (value) {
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
            final appendRule = vm.submit();
            if (appendRule != null) {
              Navigator.of(context).pop(appendRule);
            }
          },
          child: Text(S.of(context).ok),
        ),
      ],
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

class AddRuleDialog extends StatefulWidget {
  const AddRuleDialog({super.key, this.profileId});

  /// 数据域：null = 保存到全局层，否则保存到对应订阅层。
  final int? profileId;

  @override
  State<AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<AddRuleDialog> {
  // 表单 Key 属于 widget 层，留在对话框；Cubit 只持数据态
  final _formKey = GlobalKey<FormState>();
  late final AddRuleCubit _cubit = AddRuleCubit(profileId: widget.profileId);

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<AddRuleCubit>.value(
      value: _cubit,
      child: BlocBuilder<AddRuleCubit, AddRuleState>(
        builder: (context, ruleState) {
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
              key: _formKey,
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
                            child: Text(
                              element.name,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        context.read<AddRuleCubit>().updateTarget(value!),
                  ),
                  DropdownButtonFormField<RuleConfig>(
                    isExpanded: true,
                    initialValue: ruleState.inputConfig,
                    items: items,
                    onChanged: (value) =>
                        context.read<AddRuleCubit>().updateRuleConfig(value!),
                  ),
                  TextFormField(
                    decoration: InputDecoration(
                      helperText: ruleState.inputConfig.getDesc(context),
                      hintText: ruleState.inputConfig.example,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return S.of(context).pleaseInputRule;
                      }
                      final regex = ruleState.inputConfig.regex;
                      if (regex != null && !RegExp(regex).hasMatch(value)) {
                        return S.of(context).ruleFormatError;
                      }
                      return null;
                    },
                    onSaved: (value) =>
                        context.read<AddRuleCubit>().updateRuleValue(value!),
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
                onPressed: () async {
                  if (_formKey.currentState?.validate() == true) {
                    _formKey.currentState?.save();
                    // submit 落库为异步；await 后须复检 context 仍挂载
                    final entry = await context.read<AddRuleCubit>().submit();
                    if (entry != null && context.mounted) {
                      Navigator.of(context).pop(entry);
                    }
                  }
                },
                child: Text(S.of(context).ok),
              ),
            ],
          );
        },
      ),
    );
  }
}

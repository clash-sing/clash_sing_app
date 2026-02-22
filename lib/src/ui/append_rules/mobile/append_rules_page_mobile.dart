import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/ui/append_rules/vm/add_rule_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

class AppendRulesPageMobile extends ConsumerStatefulWidget {
  const AppendRulesPageMobile({super.key});

  @override
  ConsumerState<AppendRulesPageMobile> createState() => _CustomRulesPageMobileState();
}

class _CustomRulesPageMobileState extends ConsumerState<AppendRulesPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).appendRules),
        actions: [
          IconButton(
            icon: Icon(Icons.add),
            onPressed: () => _showAddRule(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Text("Custom Rules"),
      ),
    );
  }


  /// 可取消的对弹窗
  Future<bool?> _showAddRule(BuildContext context) async {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(S.of(context).addRule),
          content: _buildDialogContent(context),
        );
      },
    );
  }

  Widget _buildDialogContent(BuildContext context) {
    final ruleState = ref.watch(addRuleVmProvider);
    final items = RuleRegistry.rules.entries.map(
      (entry) {
        return DropdownMenuItem<RuleInputConfig>(
          value: entry.value,
          child: Text(entry.value.label),
        );
      },
    ).toList();

    return Column(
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
    );
  }
}

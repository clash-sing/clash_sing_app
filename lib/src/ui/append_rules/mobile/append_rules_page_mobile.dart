import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/data/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/append_rules_vm.dart';
import 'add_rule_dialog.dart';

class AppendRulesPageMobile extends ConsumerStatefulWidget {
  const AppendRulesPageMobile({super.key});

  @override
  ConsumerState<AppendRulesPageMobile> createState() => _CustomRulesPageMobileState();
}

class _CustomRulesPageMobileState extends ConsumerState<AppendRulesPageMobile> {
  @override
  Widget build(BuildContext context) {
    final rulesState = ref.watch(appendRulesVmProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).appendRules),
        actions: [
          IconButton(
            icon: Icon(Icons.add),
            onPressed: () async {
              final appendRule = await showDialog<AppendRule>(
                context: context,
                builder: (context) => AddRuleDialog(),
              );
              if (appendRule != null) {
                // TODO: add rule
                debugPrint("add rule: ${appendRule.toJson()}");
              }
            },
          ),
        ],
      ),
      body: buildList(rulesState),
    );
  }

  Widget buildList(AppendRulesState rulesState) {
    return ListView.separated(
      itemCount: rulesState.indices.length,
      itemBuilder: (context, index) {
        AppendRule? rule = AppendRuleStorage().getRule(rulesState.indices[index]);
        if (rule == null) {
          return const SizedBox.shrink();
        }
        return ListTile(
          title: Text(rule.value),
          subtitle: Text('${rule.target.name}, ${rule.name}'),
          trailing: Checkbox(
            value: false,
            onChanged: (value) {
              debugPrint("toggle rule: ${rule.toJson()}");
            },
          ),
        );
      }, separatorBuilder: (BuildContext context, int index) {
        return const Divider(height: 1,);
      },
    );
  }
}

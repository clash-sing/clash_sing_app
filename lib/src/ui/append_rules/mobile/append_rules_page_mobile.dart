import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/data/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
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
          rulesState.selectedIndices.isNotEmpty ? IconButton(
            icon: Icon(Icons.clear_all),
            onPressed: () {
              ref.read(appendRulesVmProvider.notifier).deselectAll();
            },
          ) : const SizedBox.shrink(),
          rulesState.selectedIndices.isNotEmpty ? IconButton(
            icon: Icon(Icons.select_all),
            onPressed: () {
              ref.read(appendRulesVmProvider.notifier).selectAll();
            },
          ) : const SizedBox.shrink(),
          rulesState.selectedIndices.isNotEmpty ? IconButton(
            icon: Icon(Icons.delete),
            onPressed: () {
              _showDeleteDialog(context);
            },
          ) : const SizedBox.shrink(),
          rulesState.selectedIndices.isEmpty ? IconButton(
            icon: Icon(Icons.add),
            onPressed: () async {
              final appendRule = await showDialog<AppendRule>(
                context: context,
                builder: (context) => AddRuleDialog(),
              );
              if (appendRule != null) {
                ref.read(appendRulesVmProvider.notifier).afterAdd(appendRule);
              }
            },
          ) : const SizedBox.shrink(),
          rulesState.selectedIndices.isEmpty && rulesState.indices.isNotEmpty ? IconButton(
            icon: Icon(Icons.done_all),
            onPressed: () async {
              ref.read(appendRulesVmProvider.notifier).applyAppendRules();
              SnackBarUtil.show(S.of(context).applyAppendRulesToast);
            },
          ) : const SizedBox.shrink(),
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
            value: rulesState.selectedIndices.contains(rule.index),
            onChanged: (value) {
              ref.read(appendRulesVmProvider.notifier).toggle(rule);
            },
          ),
        );
      }, separatorBuilder: (BuildContext context, int index) {
        return const Divider(height: 1,);
      },
    );
  }

  void _showDeleteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(S.of(context).confirmDelete),
          content: Text(S.of(context).confirmDeleteRule),
          actions: [
            TextButton(
              child: Text(S.of(context).cancel),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text(S.of(context).delete),
              onPressed: () {
                ref.read(appendRulesVmProvider.notifier).deleteSelected();
                Navigator.of(context).pop();
              },
            )
          ],
        );
      }
    );
  }
}

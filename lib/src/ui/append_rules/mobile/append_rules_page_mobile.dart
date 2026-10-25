import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'add_rule_dialog.dart';

class AppendRulesPageMobile extends StatelessWidget {
  const AppendRulesPageMobile({super.key});

  @override
  Widget build(BuildContext context) {
    final rulesState = context.watch<AppendRulesCubit>().state;
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).ruleManagement),
        actions: [
          rulesState.selectedIndices.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear_all),
                  onPressed: () {
                    context.read<AppendRulesCubit>().deselectAll();
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIndices.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.select_all),
                  onPressed: () {
                    context.read<AppendRulesCubit>().selectAll();
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIndices.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.delete),
                  onPressed: () {
                    _showDeleteDialog(context);
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIndices.isEmpty
              ? IconButton(
                  icon: Icon(Icons.add),
                  onPressed: () async {
                    // await 前捕获 Cubit，避免跨 async gap 使用 context
                    final cubit = context.read<AppendRulesCubit>();
                    final appendRule = await showDialog<AppendRule>(
                      context: context,
                      builder: (context) => AddRuleDialog(),
                    );
                    if (appendRule != null) {
                      cubit.afterAdd(appendRule);
                    }
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIndices.isEmpty
              ? IconButton(
                  icon: Icon(Icons.done_all),
                  onPressed: () async {
                    context.read<AppendRulesCubit>().applyAppendRules();
                    SnackBarUtil.show(S.of(context).applyAppendRulesToast);
                  },
                )
              : const SizedBox.shrink(),
        ],
      ),
      body: buildList(rulesState),
    );
  }

  Widget buildList(AppendRulesState rulesState) {
    return CustomScrollView(
      slivers: [
        SliverList.separated(
          itemCount: rulesState.indices.length,
          itemBuilder: (context, index) {
            AppendRule? rule = AppendRuleStorage().getRule(rulesState.indices[index]);
            if (rule == null) {
              return const SizedBox.shrink();
            }
            return ListTile(
              title: Text(rule.value.toString()),
              subtitle: Row(
                children: [
                  Text(
                    rule.name.toUpperCase(),
                    style: TextStyle(color: Theme.of(context).disabledColor),
                  ),
                  SizedBox(width: 8),
                  Text(rule.target.name.toLowerCase()),
                ],
              ),
              trailing: Checkbox(
                value: rulesState.selectedIndices.contains(rule.index),
                onChanged: (value) {
                  context.read<AppendRulesCubit>().toggle(rule);
                },
              ),
            );
          },
          separatorBuilder: (BuildContext context, int index) {
            return const Divider(height: 1);
          },
        ),

        /// 下面是订阅规则的展示，和上面的追加规则是分开的
        SliverList.separated(
          itemCount: rulesState.rules.length,
          itemBuilder: (context, index) {
            return OriginalRuleItem(routeRule: rulesState.rules[index]);
          },
          separatorBuilder: (BuildContext context, int index) {
            return const Divider(height: 1);
          },
        ),
      ],
    );
  }

  void _showDeleteDialog(BuildContext context) {
    // 在页面上下文捕获 Cubit：对话框位于 overlay，无法读取页面级 BlocProvider
    final cubit = context.read<AppendRulesCubit>();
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
                cubit.deleteSelected();
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }
}

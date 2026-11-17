import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'add_rule_dialog.dart';

class AppendRulesPageMobile extends StatelessWidget {
  const AppendRulesPageMobile({super.key, this.profileId});

  /// 数据域：null = 全局规则页，否则为对应订阅的规则页。
  final int? profileId;

  @override
  Widget build(BuildContext context) {
    final rulesState = context.watch<AppendRulesCubit>().state;
    return Scaffold(
      appBar: AppBar(
        // 标题按数据域切换：全局规则页 / 本订阅规则页
        title: Text(
          profileId == null
              ? S.of(context).appendRulesGlobalTitle
              : S.of(context).appendRulesProfileTitle,
        ),
        actions: [
          rulesState.selectedIds.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear_all),
                  tooltip: S.of(context).deselectAll,
                  onPressed: () {
                    context.read<AppendRulesCubit>().deselectAll();
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIds.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.select_all),
                  tooltip: S.of(context).selectAll,
                  onPressed: () {
                    context.read<AppendRulesCubit>().selectAll();
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIds.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.delete),
                  tooltip: S.of(context).delete,
                  onPressed: () {
                    _showDeleteDialog(context);
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIds.isEmpty
              ? IconButton(
                  icon: Icon(Icons.add),
                  tooltip: S.of(context).addRule,
                  onPressed: () async {
                    // await 前捕获 Cubit，避免跨 async gap 使用 context
                    final cubit = context.read<AppendRulesCubit>();
                    final entry = await showDialog<AppendRuleEntry>(
                      context: context,
                      builder: (context) => AddRuleDialog(profileId: profileId),
                    );
                    if (entry != null) {
                      cubit.afterAdd(entry);
                    }
                  },
                )
              : const SizedBox.shrink(),
          rulesState.selectedIds.isEmpty
              ? IconButton(
                  icon: Icon(Icons.done_all),
                  tooltip: S.of(context).applyAppendRules,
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
          itemCount: rulesState.entries.length,
          itemBuilder: (context, index) {
            final entry = rulesState.entries[index];
            return ListTile(
              title: Text(entry.value),
              subtitle: Row(
                children: [
                  Text(
                    entry.ruleType.toUpperCase(),
                    style: TextStyle(color: Theme.of(context).disabledColor),
                  ),
                  SizedBox(width: 8),
                  Text(entry.target),
                ],
              ),
              trailing: Checkbox(
                value: rulesState.selectedIds.contains(entry.id),
                onChanged: (value) {
                  context.read<AppendRulesCubit>().toggle(entry);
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
          itemCount: rulesState.originalRules.length,
          itemBuilder: (context, index) {
            return OriginalRuleItem(routeRule: rulesState.originalRules[index]);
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

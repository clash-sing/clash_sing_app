import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'add_rule_dialog.dart';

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
      body: SingleChildScrollView(child: Text("Custom Rules")),
    );
  }
}

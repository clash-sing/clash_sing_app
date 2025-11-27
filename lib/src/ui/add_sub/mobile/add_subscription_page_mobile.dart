import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/add_subscription_vm.dart';

class AddSubscriptionPageMobile extends ConsumerWidget {
  const AddSubscriptionPageMobile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.watch(addSubscriptionVMProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).addSubscription),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: () async {
              final success = await vm.saveSubscription();
              ref.read(subsVMProvider.notifier).refresh();
              if (success && context.mounted) {
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Form(
            key: vm.formKey,
            child: Column(
              children: [
                TextFormField(
                  decoration: InputDecoration(
                    labelText: S.of(context).subscriptionName,
                  ),
                  onSaved: (value) => vm.subscriptionName = value,
                ),
                TextFormField(
                  decoration: InputDecoration(
                    labelText: S.of(context).subscriptionLink,
                  ),
                  onSaved: (value) => vm.subscriptionLink = value!,
                  validator: (value) => vm.validateLink(
                    value,
                    S.of(context).pleaseEnterSubscriptionLink,
                    S.of(context).subscriptionLinkError,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

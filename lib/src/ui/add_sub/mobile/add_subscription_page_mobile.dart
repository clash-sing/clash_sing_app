import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/utils/input_formatter.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vm/add_subscription_vm.dart';

class AddSubscriptionPageMobile extends ConsumerStatefulWidget {
  const AddSubscriptionPageMobile({super.key});
  @override
  ConsumerState<AddSubscriptionPageMobile> createState() => _AddSubscriptionPageMobile();
}

class _AddSubscriptionPageMobile extends ConsumerState<AddSubscriptionPageMobile> {
  late TextEditingController _controllerInterval;

  @override
  void initState() {
    super.initState();
    _controllerInterval = TextEditingController(text: '1440');
    _controllerInterval.addListener(() {
      if (_controllerInterval.text == '0') {
        _controllerInterval.text = '';
      }
      setState(() {
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = ref.watch(addSubscriptionVMProvider.notifier);
    final state = ref.watch(addSubscriptionVMProvider);
    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: Text(S.of(context).addSubscription),
            actions: [
              IconButton(
                icon: const Icon(Icons.save),
                onPressed: state.isLoading ? null : () async {
                  final saveResult = await vm.saveSubscription();
                  if (saveResult.isSuccess) {
                    ref.read(subsVMProvider.notifier).refresh();
                  }
                  if (!context.mounted) return;
                  if (saveResult.isSuccess) {
                    Navigator.pop(context);
                  } else if (saveResult.errorMsg?.isNotEmpty == true) {
                    SnackBarUtil.showError(saveResult.errorMsg!);
                  }
                },
              ),
            ],
          ),
          body: SingleChildScrollView(
            child: Form(
              key: vm.formKey,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  spacing: 16.0,
                  children: [
                    TextFormField(
                      decoration: InputDecoration(
                        labelText: S.of(context).subscriptionName,
                        border: OutlineInputBorder(),
                      ),
                      onSaved: (value) => vm.subscriptionName = value,
                    ),
                    TextFormField(
                      decoration: InputDecoration(
                        labelText: S.of(context).subscriptionLink,
                        border: OutlineInputBorder(),
                      ),
                      onSaved: (value) => vm.subscriptionLink = value!,
                      validator: (value) => vm.validateLink(
                        value,
                        S.of(context).pleaseEnterSubscriptionLink,
                        S.of(context).subscriptionLinkError,
                      ),
                    ),
                    TextFormField(
                      controller: _controllerInterval,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        DigitOnlyFormatter(),
                      ],
                      decoration: InputDecoration(
                        labelText: S.of(context).updateInterval,
                        hintText: _controllerInterval.text.isEmpty ? S.of(context).disabled : null,
                        suffixText: _controllerInterval.text.isNotEmpty ? S.of(context).minutes : null ,
                        border: OutlineInputBorder(),
                      ),
                      onSaved: (value) => vm.updateInterval = int.tryParse(value ?? '0'),
                      validator: (value) => vm.validateInterval(
                        value,
                        S.of(context).updateIntervalError
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                      onPressed: () {
                      },
                      child: Row(
                        children: [
                          Icon(Icons.folder),
                          SizedBox(width: 8.0),
                          Text(S.of(context).localFile),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                      onPressed: () {
                      },
                      child: Row(
                        children: [
                          Icon(Icons.qr_code),
                          SizedBox(width: 8.0),
                          Text(S.of(context).scanQRCode),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Offstage(
          offstage: !state.isLoading,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
              alignment: Alignment.center,
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _controllerInterval.dispose();
    super.dispose();
  }
}

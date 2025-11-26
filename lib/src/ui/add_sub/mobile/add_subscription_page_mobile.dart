import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';

class AddSubscriptionPageMobile extends StatefulWidget {
  const AddSubscriptionPageMobile({super.key});

  @override
  State<AddSubscriptionPageMobile> createState() =>
      _AddSubscriptionPageMobileState();
}

class _AddSubscriptionPageMobileState extends State<AddSubscriptionPageMobile> {
  final _formKey = GlobalKey<FormState>();
  String? _subscriptionName;
  String? _subscriptionLink;

  void _onSave() {
    if (_formKey.currentState?.validate() == true) {
      _formKey.currentState?.save();
      debugPrint('$_subscriptionName, $_subscriptionLink');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).addSubscription),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: () {
          _onSave();
        })],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  decoration: InputDecoration(
                    labelText: S.of(context).subscriptionName,
                  ),
                  onSaved: (value) => _subscriptionName = value,
                ),
                TextFormField(
                  decoration: InputDecoration(
                    labelText: S.of(context).subscriptionLink,
                  ),
                  onSaved: (value) => _subscriptionLink = value,
                  validator: (value) {
                    if (value?.isNotEmpty != true) {
                      return S.of(context).pleaseEnterSubscriptionLink;
                    }
                    if (Uri.tryParse(value!.trim()) == null) {
                      return S.of(context).subscriptionLinkError;
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

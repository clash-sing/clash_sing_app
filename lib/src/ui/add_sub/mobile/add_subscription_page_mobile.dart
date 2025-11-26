import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';

class AddSubscriptionPageMobile extends StatefulWidget {
  const AddSubscriptionPageMobile({super.key});

  @override
  State<AddSubscriptionPageMobile> createState() => _AddSubscriptionPageMobileState();
}

class _AddSubscriptionPageMobileState extends State<AddSubscriptionPageMobile> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).addSubscription),
      ),
      body: Center(
        child: Text(S.of(context).addSubscription),
      ),
    );
  }
}

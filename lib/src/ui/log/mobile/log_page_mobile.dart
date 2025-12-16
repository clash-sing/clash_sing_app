import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LogPageMobile extends ConsumerStatefulWidget {
  const LogPageMobile({super.key});

  @override
  ConsumerState<LogPageMobile> createState() => _LogPageMobileState();
}

class _LogPageMobileState extends ConsumerState<LogPageMobile> {
  final List<String> logs = [];

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
      ),
      body: _buildLogList(),
    );
  }

  Widget _buildLogList() {
    final List<String> newLogs = ref.watch(logStreamProvider).value ?? [];
    logs.addAll(newLogs);
    return ListView.builder(
      itemCount: logs.length,
      itemBuilder: (BuildContext context, int index) {
        return ListTile(
          title: Text(logs[index]),
        );
      },
    );
  }

}

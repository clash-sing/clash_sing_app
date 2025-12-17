import 'package:clash_sing_app/src/common/app_constants.dart';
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
  // 保存取消监听的函数
  ProviderSubscription<AsyncValue<List<String>>>? subscription;

  // INFO, ERROR, WARN

  @override
  void initState() {
    super.initState();
  }

  void _listenLogs(AsyncValue<List<String>>? previous, AsyncValue<List<String>> next) {
    final List<String> newLogs = next.value ??  [];
    for (final String log in newLogs) {
      logs.add(log.replaceAll(ansiEscapeRegex, ''));
    }
    if (mounted) {
      setState(() {
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    subscription ??= ref.listenManual(logStreamProvider, _listenLogs);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Logs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.pause),
            onPressed: () {
              // 取消监听
              subscription?.pause();
              setState(() {
                logs.clear();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.play_arrow),
            onPressed: () {
              // 取消监听
              subscription?.resume();
            },
          ),
        ],
      ),
      body: _buildLogList(),
    );
  }

  Widget _buildLogList() {
    return ListView.builder(
      itemCount: logs.length,
      itemBuilder: (BuildContext context, int index) {
        return ListTile(
          title: Text(logs[index]),
        );
      },
    );
  }

  @override
  dispose() {
    super.dispose();
    subscription?.close();
    subscription = null;
  }

}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

final flutterSingBoxProvider = Provider<FlutterSingBox>((ref) {
  // 这个实例会在整个 App 的生命周期中被共享
  return FlutterSingBox();
});

final clashModeStreamProvider = StreamProvider<ClientClashMode>((ref) {
  ref.keepAlive();
  final singBox = ref.watch(flutterSingBoxProvider);
  return singBox.clashModeStream;
});

final connectedStreamProvider = StreamProvider<ClientStatus>((ref) {
  ref.keepAlive();
  final singBox = ref.watch(flutterSingBoxProvider);
  return singBox.connectedStatusStream.map((event) {
    debugPrint('sing_box_providers >> ClientStatus: $event');
    return event;
  });
  // return singBox.connectedStatusStream;
});

final proxyStateStreamProvider = StreamProvider<ProxyState>((ref) {
  ref.keepAlive();
  final singBox = ref.watch(flutterSingBoxProvider);
  return singBox.proxyStateStream.map((event) {
    debugPrint('sing_box_providers >> ProxyState: $event');
    return event;
  });
  // return singBox.proxyStateStream;
});

final groupStreamProvider = StreamProvider<List<ClientGroup>>((ref) {
  ref.keepAlive();
  final singBox = ref.watch(flutterSingBoxProvider);
  return singBox.groupStream.map((event) {
    debugPrint('sing_box_providers >> ClientGroup: $event');
    return event;
  });
});

final logStreamProvider = StreamProvider<List<String>>((ref) {
  ref.keepAlive();
  final singBox = ref.watch(flutterSingBoxProvider);
  return singBox.logStream;
});
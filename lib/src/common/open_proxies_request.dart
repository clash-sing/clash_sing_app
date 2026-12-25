import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/close_pages.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// 安卓通知上的「选节点」：App 已经在运行时切到节点页，盖着没保存的表单时留在原处。
/// App 没在运行时不经过这里：`MainActivity` 直接把节点页当作打开的第一页。
void listenOpenProxies(GoRouter router) {
  const MethodChannel(openProxiesChannel).setMethodCallHandler((call) async {
    if (call.method != 'openProxies') return;
    if (await closePagesAbove(router.routerDelegate.navigatorKey.currentState)) {
      router.go(AppRouter.proxies);
    }
  });
}

import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/close_pages.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopHomeRequest, desktopProxiesRequest;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// 安卓通知上的「选节点」切到节点页，「VPN 已断开」那条通知切到主页：App 已经在运行时用，盖着没保存的表单时留在原处。
/// App 没在运行时不经过这里：`MainActivity` 直接把那一页当作打开的第一页。
void listenOpenProxies(GoRouter router) {
  const MethodChannel(openProxiesChannel).setMethodCallHandler((call) async {
    final home = call.method == 'openHome';
    if (!home && call.method != 'openProxies') return;
    if (await closePagesAbove(router.routerDelegate.navigatorKey.currentState, retry: true)) {
      router.go(home ? AppRouter.home : AppRouter.proxies);
      // 带侧栏的主框架（平板、横屏的手机）里日志不是路由，换路由收不起它：由主框架自己收
      (home ? desktopHomeRequest : desktopProxiesRequest).value++;
    }
  });
}

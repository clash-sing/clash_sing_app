import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/split_tunneling_page.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:clash_sing_app/src/ui/global_settings/global_settings_page.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'dropdown_state_service.dart';

class AppRouter {
  static const String home = '/';
  static const String proxies = '/proxies';
  // static const String outbounds = '/outbounds';
  static const String subs = '/subs';
  static const String appendRules = '/append_rules';
  static const String splitTunneling = '/split_tunneling';

  static const String log = '/log';
  // TV 端局域网 Web 导入全屏页（手机端无入口，不可达）
  static const String tvWebImport = '/tv-web-import';
  static const String settings = '/settings';
  static const String editSub = '/subscription/:id';

  /// 订阅规则页：订阅编辑页的子路由（顶层路由）。
  /// 不能复用 shell 分支内的 [appendRules]——从顶层路由 push shell 内路由
  /// 会让 shell 页的 GlobalKey 重复入栈，Navigator 触发 keyReservation
  /// 断言后框架状态损坏（debug 红屏 / release 卡死）。
  static const String editSubAppendRules = '$editSub/append_rules';
  static const String globalSettings = '$settings/global_settings';

  /// 指定订阅的规则页实际路径（[editSubAppendRules] 填充 id 占位）。
  static String editSubAppendRulesOf(int profileId) =>
      editSubAppendRules.replaceFirst(':id', '$profileId');

  AppRouter._internal();
  static final AppRouter _instance = AppRouter._internal();
  factory AppRouter() => _instance;
  final GoRouter _router = GoRouter(
    navigatorKey: navigatorKey,
    observers: [dropdownStateService],
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainPage(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: home,
                builder: (BuildContext context, GoRouterState state) {
                  return const HomePage();
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: proxies,
                builder: (BuildContext context, GoRouterState state) {
                  return const ProxiesPage();
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: subs,
                builder: (BuildContext context, GoRouterState state) {
                  return const SubsPage();
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: appendRules,
                builder: (BuildContext context, GoRouterState state) {
                  // 可选 profileId query 参数：无参/非法 = 全局规则页；
                  // 订阅编辑页以 ?profileId=N 进入本订阅规则页
                  final profileId = int.tryParse(
                    state.uri.queryParameters['profileId'] ?? '',
                  );
                  return AppendRulesPage(profileId: profileId);
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: settings,
                builder: (BuildContext context, GoRouterState state) {
                  return const SettingsPage();
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: editSub,
        builder: (BuildContext context, GoRouterState state) {
          final int? id = int.tryParse(state.pathParameters['id'] ?? '');
          return SubscriptionPage(profileId: id);
        },
        routes: [
          // 订阅编辑页 → 本订阅规则页：与编辑页同属顶层路由，避免跨
          // shell 分支导航的 GlobalKey 冲突（详见 editSubAppendRules 注释）
          GoRoute(
            path: 'append_rules',
            builder: (BuildContext context, GoRouterState state) {
              final int? id = int.tryParse(state.pathParameters['id'] ?? '');
              return AppendRulesPage(profileId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: globalSettings,
        builder: (BuildContext context, _) {
          return GlobalSettingsPage();
        },
      ),
      GoRoute(
        path: splitTunneling,
        builder: (BuildContext context, _) {
          return SplitTunnelingPage();
        },
      ),
      GoRoute(
        path: log,
        builder: (BuildContext context, _) {
          return LogPage();
        },
      ),
      GoRoute(
        path: tvWebImport,
        builder: (BuildContext context, GoRouterState state) {
          return const WebImportPageTv();
        },
      ),
    ],
  );
  GoRouter get router => _router;
}

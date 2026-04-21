import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/ui/append_rules/append_rules_page.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/split_tunneling_page.dart';
import 'package:clash_sing_app/src/ui/subscription/subscription_page.dart';
import 'package:clash_sing_app/src/ui/global_settings/global_settings_page.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/overwrite/overwrite_page.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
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
  static const String settings = '/settings';
  static const String editSub = '/subscription/:id';
  static const String globalSettings = '$settings/global_settings';
  static const String singBoxOverwrite = '$settings/overwrite';

  AppRouter._internal();
  static final AppRouter _instance = AppRouter._internal();
  factory AppRouter() => _instance;
  final GoRouter _router = GoRouter(
    navigatorKey: navigatorKey,
    observers: [dropdownStateService],
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainPage(navigationShell: navigationShell,);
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
                  return const AppendRulesPage();
                },
              ),
            ],
          ),
/*
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: log,
                builder: (BuildContext context, GoRouterState state) {
                  return const LogPage();
                },
              ),
            ],
          ),
*/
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
          return SubscriptionPage(
            profileId: id,
          );
        },
      ),
      GoRoute(
        path: globalSettings,
        builder: (BuildContext context, _) {
          return GlobalSettingsPage();
        },
      ),
      GoRoute(
        path: singBoxOverwrite,
        builder: (BuildContext context, _) {
          return OverwritePage();
        },
      ),
      GoRoute(
        path: splitTunneling,
        builder: (BuildContext context, _) {
          return SplitTunnelingPage();
        },
      ),
    ],
  );
  GoRouter get router => _router;
}
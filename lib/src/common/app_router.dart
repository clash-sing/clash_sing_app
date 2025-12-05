import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/ui/add_sub/add_subscription_page.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/settings/settings_page.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'dropdown_state_service.dart';

class AppRouter {
  static const String home = '/';
  static const String subs = '/subs';
  static const String settings = '/settings';
  static const String addSub = '/add_sub/:id';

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
        path: addSub,
        builder: (BuildContext context, GoRouterState state) {
          final int? id = int.tryParse(state.pathParameters['id'] ?? '');
          return AddSubscriptionPage(
            profileId: id,
          );
        },
      ),
    ],
  );
  GoRouter get router => _router;
}
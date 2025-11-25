import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../ui/home/home_page.dart';

class AppRouter {
  static const String home = '/';

  AppRouter._internal();
  static final AppRouter _instance = AppRouter._internal();
  factory AppRouter() => _instance;
  final GoRouter _router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: home,
        builder: (BuildContext context, GoRouterState state) {
          return const HomePage();
        },
      ),
    ],
  );
  GoRouter get router => _router;
}
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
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
import 'package:material_ui/material_ui.dart';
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

  /// 打开 [editSub] 时放在 `extra` 里：说明是从订阅页进来的（失败行的「编辑」、「…」里的
  /// 「编辑订阅」）。保存后触发的那一次更新失败时不弹提示条——回到订阅页，条目里有那一行。
  static const String fromSubscriptionsPage = 'from-subscriptions-page';

  /// 同上，并且是为了证书问题来的（失败行的「证书设置」）：打开后滚到「跳过证书校验」那一节。
  static const String fromSubscriptionsPageCertificate = 'from-subscriptions-page-certificate';

  /// 打开 [editSub] 添加订阅时 `extra` 里带的一键导入链接（见 `ImportLinkService`）；别的 `extra` 不算。
  static ImportLink? importLinkOf(Object? extra) => extra is ImportLink ? extra : null;

  /// 打开 [editSub] 时 `extra` 说的是什么：是不是从订阅页来的、是不是为证书来的。
  /// 为证书来的也算从订阅页来的。认不出来的 `extra` 两样都不是。
  static ({bool fromSubscriptionsPage, bool focusCertificate}) editSubOrigin(Object? extra) => (
    fromSubscriptionsPage: extra == fromSubscriptionsPage || extra == fromSubscriptionsPageCertificate,
    focusCertificate: extra == fromSubscriptionsPageCertificate,
  );

  /// 订阅规则页：订阅编辑页的子路由（顶层路由）。
  /// 不能复用 shell 分支内的 [appendRules]——从顶层路由 push shell 内路由
  /// 会让 shell 页的 GlobalKey 重复入栈，Navigator 触发 keyReservation
  /// 断言后框架状态损坏（debug 红屏 / release 卡死）。
  static const String editSubAppendRules = '$editSub/append_rules';
  static const String globalSettings = '$settings/global_settings';

  /// 手机上从设置页进的规则页（顶层路由，不在底部导航里）。
  static const String settingsAppendRules = '$settings/append_rules';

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
                  return AppendRulesPage(profileId: profileId, inShell: true);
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
        // 鼠标操作的平台上是一块对话框，后面的界面还在；触控的平台照旧整页（见 DesktopDialogPage）
        pageBuilder: (BuildContext context, GoRouterState state) {
          final int? id = int.tryParse(state.pathParameters['id'] ?? '');
          final origin = editSubOrigin(state.extra);
          final importLink = importLinkOf(state.extra);
          return _formPage(
            state,
            // 添加只有两三个输入框；编辑的字段多
            maxHeight: id == null ? 348 : 680,
            // 和页面自己的标题同一句
            label: (context) => id == null ? S.of(context).addSubscription : S.of(context).editSubscription,
            child: SubscriptionPage(
              profileId: id,
              fromSubscriptionsPage: origin.fromSubscriptionsPage,
              focusCertificate: origin.focusCertificate,
              importLink: importLink,
            ),
          );
        },
        routes: [
          // 订阅编辑页 → 本订阅规则页：与编辑页同属顶层路由，避免跨
          // shell 分支导航的 GlobalKey 冲突（详见 editSubAppendRules 注释）
          GoRoute(
            path: 'append_rules',
            pageBuilder: (BuildContext context, GoRouterState state) {
              final int? id = int.tryParse(state.pathParameters['id'] ?? '');
              return _formPage(
                state,
                maxHeight: 680,
                label: (context) =>
                    id == null ? S.of(context).appendRulesGlobalTitle : S.of(context).appendRulesProfileTitle,
                child: AppendRulesPage(profileId: id),
              );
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
        path: settingsAppendRules,
        pageBuilder: (BuildContext context, GoRouterState state) {
          return _formPage(
            state,
            maxHeight: 680,
            label: (context) => S.of(context).appendRules,
            child: const AppendRulesPage(switchScope: true),
          );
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

/// 表单这类二级页面的页面对象。
///
/// 触控的平台：和 go_router 默认生成的一样（MaterialPage，带 key、name、参数、恢复 id），
/// 转场和返回手势都不变。鼠标操作的平台：一块对话框（见 [DesktopDialogPage]），[label] 是它读给
/// 读屏的名字。
Page<void> _formPage(
  GoRouterState state, {
  required Widget child,
  required double maxHeight,
  required String Function(BuildContext context) label,
}) {
  final name = state.name ?? state.path;
  final arguments = <String, String>{...state.pathParameters, ...state.uri.queryParameters};
  if (!isDesktopPlatform) {
    return MaterialPage<void>(
      key: state.pageKey,
      name: name,
      arguments: arguments,
      restorationId: state.pageKey.value,
      child: child,
    );
  }
  return DesktopDialogPage<void>(
    key: state.pageKey,
    name: name,
    arguments: arguments,
    maxHeight: maxHeight,
    label: label,
    child: child,
  );
}

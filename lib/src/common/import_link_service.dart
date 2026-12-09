import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// 接收订阅面板「一键导入」打开 App 时带来的链接（Android：`AndroidManifest.xml` 里
/// VIEW + BROWSABLE 的 intent-filter 挂在 `ImportLinkActivity`，由它转给 `MainActivity`；
/// Windows：安装器 `setup.iss` 注册协议，命令行带着链接启动，已在运行时由第二个实例转给主窗口，
/// 见 `windows/runner/main.cpp`、`flutter_window.cpp`）。
///
/// Dart 第一次来取（`takeImportLink`）之前收到的链接——启动 App 的那个，和首帧之前又来的——
/// 原生侧按到达顺序排着，一次交过来，取一次就清掉；之后收到的由原生侧推过来（`importLink`）。
/// 认得的在下一帧画完后交给 [start] 的 `open`，同一帧里到的只交最后一条；认不出来的丢掉。
///
/// 单例 + [ImportLinkService.forTest]，与 `TvDetectService` 等服务同一写法。
class ImportLinkService {
  ImportLinkService._(this._channel);

  /// 测试用：换一条通道构造隔离实例，不影响 [instance]
  factory ImportLinkService.forTest(MethodChannel channel) => ImportLinkService._(channel);

  static final ImportLinkService instance = ImportLinkService._(const MethodChannel(importLinkChannel));

  final MethodChannel _channel;

  /// 等下一帧画完再交给 open 的链接（同一帧里到的，后到的替换先到的）
  ImportLink? _waiting;

  /// 开始接收：先取原生侧排着的链接，之后 App 运行时收到的也交给 [open]。
  /// 原生侧没有这条通道（Android、Windows 以外的平台）时什么都不做。
  ///
  /// 电视上不打开：添加页是手机的界面，遥控器的方向键进了链接输入框就出不来，走不到「保存」；
  /// 电视加订阅走网页导入（`WebImportPageTv`）。链接照常取走、照常接收，只记一条日志就丢掉：
  /// 不取的话原生侧一直排着，之后来的也都堆在那里。
  Future<void> start(void Function(ImportLink link) open) async {
    final tv = TvDetectService.instance.isTv;
    // 原生侧排着的要先处理：在它们取回来之前推来的也先排着，取回来以后和它们一起按到达的顺序算
    List<Object?>? early = [];
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'importLink') return;
      if (tv) {
        _dropOnTv(1);
      } else if (early != null) {
        early.add(call.arguments);
      } else {
        _handle(call.arguments, open);
      }
    });
    List<String>? taken;
    try {
      taken = await _channel.invokeListMethod<String>('takeImportLink');
    } on MissingPluginException {
      // 这个平台没有一键导入
    } on PlatformException catch (e, s) {
      AppLogger.w('取一键导入链接失败', tag: 'ImportLink', error: e, stackTrace: s);
    }
    final queued = early;
    early = null;
    if (tv) {
      if (taken != null && taken.isNotEmpty) _dropOnTv(taken.length);
      return;
    }
    for (final raw in [...?taken, ...queued]) {
      _handle(raw, open);
    }
  }

  void _dropOnTv(int count) {
    // 不记链接本身：里面可能有订阅的令牌
    AppLogger.i('电视上不打开一键导入链接（电视加订阅走网页导入），丢掉 $count 条', tag: 'ImportLink');
  }

  void _handle(Object? raw, void Function(ImportLink link) open) {
    final link = _parse(raw);
    if (link != null) _openAfterFrame(link, open);
  }

  /// 下一帧画完后再打开：同一帧里连着打开几个，导航还没重建，后一个看不到前一个，会叠成几页；
  /// 一个都还没显示过，只打开最后一条。App 在后台时等回到前台出了帧再打开
  void _openAfterFrame(ImportLink link, void Function(ImportLink link) open) {
    final scheduled = _waiting != null;
    _waiting = link;
    if (scheduled) {
      // 不记链接本身：里面可能有订阅的令牌
      AppLogger.i('同一帧里收到多条一键导入链接，只打开最后一条', tag: 'ImportLink');
      return;
    }
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      final waiting = _waiting;
      _waiting = null;
      if (waiting != null) open(waiting);
    });
    binding.ensureVisualUpdate();
  }

  ImportLink? _parse(Object? raw) {
    if (raw == null) return null;
    final link = parseImportLink(raw is String ? raw : null);
    if (link == null) {
      // 不记链接本身：里面可能有订阅的令牌
      AppLogger.w('收到认不出来的一键导入链接，已忽略', tag: 'ImportLink');
    }
    return link;
  }
}

/// 打开填好 [link] 的添加订阅页。最上面已经是一键导入打开的添加页、而且可以直接离开时换成新的，
/// 不叠第二个：连着点了两次，返回一次就回到原来的页面。其余情况叠在上面：用户自己打开的添加页、
/// 改过还没保存或正在保存的导入页（它的 PopScope 不放行）、上面开着面板的，都留着。
void openImportLink(GoRouter router, ImportLink link) {
  if (AppRouter.importLinkOf(router.state.extra) != null && _topPageCanLeave(router)) {
    router.pushReplacement(AppRouter.editSub, extra: link);
  } else {
    router.push(AppRouter.editSub, extra: link);
  }
}

/// 最上面是一个整页（不是面板、确认框），并且它的返回会放行。鼠标操作的平台上添加页是一块
/// 对话框（`DesktopDialogRoute`），它就是那一页，也算。
bool _topPageCanLeave(GoRouter router) {
  Route<dynamic>? top;
  // 谓词第一次就返回 true：只取到最上面那个路由，不关任何东西
  router.routerDelegate.navigatorKey.currentState?.popUntil((route) {
    top = route;
    return true;
  });
  final route = top;
  return route != null &&
      (route is PageRoute || route is DesktopDialogRoute) &&
      route.popDisposition == RoutePopDisposition.pop;
}

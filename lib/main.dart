import 'dart:async';
import 'dart:ui';

import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/desktop/smooth_wheel.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/services.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/settings/settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/common/background_subscription_update.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/background_traffic.dart';
import 'package:clash_sing_app/src/common/bundled_root_certs.dart';
import 'package:clash_sing_app/src/common/cjk_font_loader.dart';
import 'package:clash_sing_app/src/common/emoji_font_loader.dart';
import 'package:clash_sing_app/src/common/import_link_service.dart';
import 'package:clash_sing_app/src/common/notification_labels.dart';
import 'package:clash_sing_app/src/common/open_proxies_request.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart' show desktopMenuCommands;
import 'package:clash_sing_app/src/desktop/exit_proxy_service.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/mac_menu_titles.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/desktop/reduced_motion.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart'
    show desktopAddSubscriptionRequest, desktopSettingsRequest;
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/app_database.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/migration_runner.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/theme/stable_density.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/tv/update_interval_backfill.dart';
import 'package:clash_sing_app/src/ui/home/tv/tv_intro.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_root.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/ui/widgets/esc_to_back.dart';
import 'package:clash_sing_app/src/ui/widgets/vpn_error_listener.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/src/utils/kernel_init_policy.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:mmkv/mmkv.dart';

import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:path/path.dart' as p;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart' show TitleBarStyle;

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// 没有被捕获的异步异常：只写日志。原文是给开发者看的，用户看了不知道要做什么；用户自己点的操作没有
/// 成功时，由那个操作提示。
bool onUncaughtError(Object error, StackTrace stack) {
  AppLogger.e('Unhandled $error', error: error, stackTrace: stack);
  return true;
}

void main(List<String> args) async {
  AppLogger.muteDebugPrint();
  if (io.Platform.isWindows) {
    DesktopBinding();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  // 捕获 Dart 层未处理的异步异常
  PlatformDispatcher.instance.onError = onUncaughtError;
  // 全局 Flutter 错误，捕获 framework 层错误（布局溢出、渲染异常等）
  FlutterError.onError = (details) {
    // FlutterError.presentError(details);
    AppLogger.e(
      'Unhandled ${details.exception}',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  // get_it 装配：VpnBloc 等全局对象在此注册
  initDependencies();

  io.Directory? mmkvDir;
  if (io.Platform.isWindows) {
    final storageDir = await CoreStorage().getStorageDirectory();
    mmkvDir = io.Directory(p.join(storageDir.path, 'mmkv'));
  }
  final rootDir = await MMKV.initialize(rootDir: mmkvDir?.path);
  debugPrint('MMKV for flutter with rootDir = $rootDir');
  // macOS 原生桌面桥接：注册顶栏菜单里应用自己的几项（设置、添加订阅、使用帮助）与 .terminateLater 异步退出清理回调，
  // 并在窗口初始化前读取 SMAppService 开机自启状态与登录项启动标记。
  if (io.Platform.isMacOS) {
    MacDesktopChannel.instance.attach(
      onOpenSettings: () async {
        await TrayService.instance.showWindow();
        desktopSettingsRequest.value++;
      },
      onAddSubscription: () async {
        await TrayService.instance.showWindow();
        desktopAddSubscriptionRequest.value++;
      },
      onMenuCommand: (command) async {
        await TrayService.instance.showWindow();
        desktopMenuCommands.add(command);
      },
      onOpenHelp: () async {
        final context = navigatorKey.currentContext;
        if (context != null) await launchUrl(Uri.parse(helpHomeUrl(Localizations.localeOf(context))));
      },
      onPrepareForTerminate: () async {
        await TrayService.instance.prepareQuit();
        return {'keepProxyOnExit': SettingsStorage().keepProxyOnExit};
      },
    );
    await AutoStartService.instance.init();
  }
  // 窗口在 MMKV 之后：要读上次关掉时窗口的位置和尺寸
  // 开机自启：窗口不弹出来，只在托盘/菜单栏里。托盘没起来时仍然显示窗口，不然找不到它
  final startHidden =
      (io.Platform.isWindows && args.contains(autoStartArg)) ||
      (io.Platform.isMacOS &&
          (args.contains(autoStartArg) || AutoStartService.instance.launchedAtLogin));
  await prepareDesktopWindow();
  await ReducedMotion.instance.refresh();
  await MacDesktopChannel.instance.syncScrollbars();
  await TrayService.instance.init();
  // Windows 以前开的开机自启没有带启动参数：重写一次，带上（开着才写）
  if (io.Platform.isWindows && AutoStartService.instance.isEnabled) {
    await AutoStartService.instance.enable();
  }
  await PubspecReader().init();
  // 仅 Android / Windows / macOS 有可用的内核实现；iOS 原生侧仍是 stub，
  // 调用 init 会抛 MissingPluginException 并中断启动链（runApp 不会执行）。
  if (shouldInitKernel()) {
    await sl<FlutterSingBox>().init();
  }
  // TV 设备形态检测（详见 src/tv/tv_detect.dart）
  await TvDetectService.instance.init();
  // 电视冷启动：主屏第一次出现时接住系统启动画面放一次开场（详见 src/ui/home/tv/tv_intro.dart）
  if (TvDetectService.instance.isTv) await TvIntro.armFromDevice();
  // 出厂屏幕密度：等比放大据此跟随系统「显示大小」（详见 src/theme/stable_density.dart）
  await StableDensity.instance.init();
  // 注册 Windows 彩色 emoji 字体和随包的中文字体，装上随包的根证书（互不依赖，一起读）
  await Future.wait([EmojiFontLoader.load(), CjkFontLoader.load(), BundledRootCerts.install()]);

  // SQLite 数据库初始化与一次性迁移(须在 MMKV 初始化与 PubspecReader 之后:
  // 迁移读旧 MMKV 数据,buildNumber 依赖 pubspec 已加载)
  if (io.Platform.isAndroid) await waitForBackgroundUpdate();
  final db = AppDatabase.instance;
  try {
    await migrateIfNeeded(db: db, currentBuild: PubspecReader().buildNumber);
  } catch (error, stackTrace) {
    // 迁移失败不阻断启动:标记不写、下次启动重跑(步骤幂等),本次以空库运行
    AppLogger.e(
      '一次性迁移失败,本次以空库继续启动',
      error: error,
      stackTrace: stackTrace,
    );
  }
  // 等待两个 Repository 的首次缓存加载完成,消除「同步读拿到空快照」的窗口
  // (lazy 单例:此处首次访问才构造,必在迁移完成之后)
  await sl<ProfileRepository>().ready;
  await sl<AppendRuleRepository>().ready;
  // 电视上早先导入的订阅没有更新周期，从不自动更新：补成每天一次
  // （详见 src/tv/update_interval_backfill.dart）。失败不阻断启动，下次启动再补。
  try {
    await fillMissingUpdateInterval(sl<ProfileRepository>(), isTv: TvDetectService.instance.isTv);
  } catch (error, stackTrace) {
    AppLogger.e('补写电视订阅的更新周期失败，下次启动再补', error: error, stackTrace: stackTrace);
  }

  // 启动时刷新生效配置：升级前生成的档案没有规则集本地兜底路径，
  // 首次连接仍可能卡在远程下载；merge 会幂等补上 initial_path
  // （clash_sing_app#27）。失败不阻断启动，继续使用已落盘配置。
  try {
    await MergeSingboxConfig.merge();
  } catch (error, stackTrace) {
    AppLogger.e(
      '启动时刷新生效配置失败，本次以已落盘配置继续',
      error: error,
      stackTrace: stackTrace,
    );
  }

  runApp(appProviders(child: const MyApp()));
  // 界面画出来以后才显示窗口：上面的初始化还在走的时候不先摆一个空窗口；
  // 开机自启且托盘已就绪时留在托盘里不显示
  if (isDesktopPlatform && (!startHidden || !TrayService.instance.isReady)) {
    if (io.Platform.isMacOS) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showDesktopWindow());
    } else {
      unawaited(WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) => showDesktopWindow()));
    }
  } else if (io.Platform.isMacOS && startHidden && TrayService.instance.isReady) {
    DesktopWindow.instance.hide();
  }

  // 订阅自动更新：runApp 后启动；首帧后延迟首次补齐，之后按周期轮询
  sl<SubscriptionAutoUpdater>().start();

  if (io.Platform.isAndroid) BackgroundTraffic(sl<VpnBloc>()).start();

  // 订阅面板的一键导入：首帧之后再取启动 App 的那个链接，路由这时已经建好。
  // 只打开填好链接的添加订阅页，保存由用户点
  WidgetsBinding.instance.addPostFrameCallback((_) {
    ImportLinkService.instance.start((link) => openImportLink(AppRouter().router, link));
    listenOpenProxies(AppRouter().router);
  });
}

/// 根部提供的全部 Bloc / Cubit，实例都来自 [sl]。
@visibleForTesting
Widget appProviders({required Widget child}) => MultiBlocProvider(
  providers: [
    VpnBlocProvider(
      create: (_) => sl<VpnBloc>()..add(const VpnInitRequested()),
    ),
    BlocProvider(create: (_) => sl<SettingsCubit>()),
    BlocProvider(create: (_) => sl<ProfileCubit>()),
    BlocProvider(create: (_) => sl<GlobalSettingsCubit>()),
    BlocProvider(create: (_) => sl<SubscriptionItemCubit>()),
    // 连上后的那次测速由它发起，不能等页面取用才创建：电视端的主页不用它
    BlocProvider(lazy: false, create: (_) => sl<GroupCubit>()),
    BlocProvider(create: (_) => sl<HomeProxiesCubit>()),
    BlocProvider(create: (_) => sl<ProxiesCubit>()),
    BlocProvider(create: (_) => sl<SubsCubit>()),
    BlocProvider(create: (_) => sl<HomeConnectCubit>()),
    BlocProvider(create: (_) => sl<WindowsServiceCubit>()),
  ],
  child: child,
);

/// 推迟到窗口第一次显示时再做的最大化（见 [prepareDesktopWindow]、[showDesktopWindow]），只用一次。
bool _maximizeOnFirstShow = false;

/// 桌面端窗口初始化：设好标题栏、尺寸和位置，不显示（显示见 [showDesktopWindow]）。
@visibleForTesting
Future<void> prepareDesktopWindow() async {
  if (!io.Platform.isWindows && !io.Platform.isLinux && !io.Platform.isMacOS) {
    return;
  }
  _maximizeOnFirstShow = false;
  // 屏幕的可用区域取不到时（插件报错）照默认尺寸开
  Size? available;
  Offset? origin;
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    available = display.visibleSize;
    origin = display.visiblePosition;
  } catch (_) {}
  final minimum = minimumWindowSizeFor(available);
  // 上次关掉时的位置和尺寸：还在某一块屏幕上（Windows 上还要缩放和启动窗口现在的相同）就照着开（见 restoredWindowBounds）
  Rect? restored;
  try {
    final displays = await screenRetriever.getAllDisplays();
    final saved = SettingsStorage().windowBounds;
    restored = restoredWindowBounds(
      saved: saved?.bounds,
      savedScale: saved?.scale,
      scale: DesktopWindow.instance.devicePixelRatio,
      displays: [
        for (final d in displays)
          if (d.visiblePosition != null && d.visibleSize != null) d.visiblePosition! & d.visibleSize!,
      ],
      minimum: minimum,
    );
  } catch (_) {}
  // 上次退出时是最大化的：留到显示窗口那一步再最大化（对隐藏的窗口最大化会把它显示出来）
  if (SettingsStorage().windowMaximized) {
    _maximizeOnFirstShow = true;
  }
  final size =
      restored?.size ?? fitInitialWindowSize(preferred: const Size(856, 700), minimum: minimum, available: available);
  // 位置和尺寸用同一块屏幕（主屏幕）的可用区域来算。取不到可用区域时不定位，位置交给系统
  final position =
      restored?.topLeft ??
      (available == null || available.isEmpty || origin == null
          ? null
          : initialWindowPosition(size: size, origin: origin, available: available));
  DesktopWindow.instance.configure(
    size: size,
    minimumSize: minimum,
    title: 'Clash Sing',
    // Windows、macOS 不要系统标题栏（它的灰和界面的底色对不上）：窗口顶上那一条见 WindowCaptionBar，
    // Windows 的三个按钮自己画，macOS 的红黄绿由系统画在那一条的左边。Linux 仍是系统标题栏
    titleBarStyle: ownsTitleBar(defaultTargetPlatform) ? TitleBarStyle.hidden : TitleBarStyle.normal,
    position: position,
  );
}

/// 显示窗口并放到最前面（上次退出时是最大化的就先最大化）。
@visibleForTesting
Future<void> showDesktopWindow() async {
  if (_maximizeOnFirstShow) {
    _maximizeOnFirstShow = false;
    DesktopWindow.instance.maximize();
  }
  DesktopWindow.instance.show();
  DesktopWindow.instance.focus();
}

Timer? _saveBoundsTimer;

/// 移动、改大小、最大化和还原以后用。只有 macOS 要等停下来了再记：它的最大化和还原是一段动画，
/// 中途也发这些事件，马上记的话会把中间的尺寸当成普通尺寸存下。
/// 别的平台没有这段动画，马上记：等的话，紧接着的最大化或最小化会让前一次的变化记不下来。
@visibleForTesting
void saveWindowBoundsSoon() {
  if (defaultTargetPlatform != TargetPlatform.macOS) {
    saveWindowBounds();
    return;
  }
  _saveBoundsTimer?.cancel();
  _saveBoundsTimer = Timer(const Duration(milliseconds: 500), saveWindowBounds);
}

/// 记住窗口现在的位置和尺寸。
@visibleForTesting
void saveWindowBounds() {
  _saveBoundsTimer?.cancel();
  if (_maximizeOnFirstShow) return;
  try {
    // 最小化时窗口被挪到屏幕外面，那个位置不记
    if (DesktopWindow.instance.isMinimized) return;
    // macOS 全屏时 isMaximized 是 false：整屏的尺寸不当成普通位置记下，留着全屏之前的那一份
    if (DesktopWindow.instance.isFullScreen) return;
    final maximized = DesktopWindow.instance.isMaximized;
    SettingsStorage().windowMaximized = maximized;
    if (!maximized) {
      // 缩放和位置一起存：Windows 上逻辑像素按它换算成物理像素（见 restoredWindowBounds）
      final scale = DesktopWindow.instance.devicePixelRatio;
      SettingsStorage().windowBounds = (bounds: DesktopWindow.instance.bounds, scale: scale);
    }
  } catch (e) {
    AppLogger.w('记住窗口位置失败: $e');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with DesktopWindowListener, WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 仅桌面平台启用窗口关闭拦截;移动端无窗口关闭事件。
    if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS) {
      DesktopWindow.instance.addListener(this);
      DesktopWindow.instance.setPreventClose(true);
    }
    // 首帧渲染完成后再触发启动时的自动更新检查,不与初始化链抢资源。
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoCheckUpdate());
  }

  /// 启动时按设置静默检查新版本:仅在发现新版本时弹窗提醒,
  /// 检查失败完全静默(仅记日志)。延迟数秒避开启动高峰。
  /// 同一个本地日只自动检查一次：今天已经检查成功就不再检查，失败的下次启动再试。
  /// 日期在检查前取：发现新版本时要等弹窗关闭才返回，弹窗跨过午夜才关也记检查的那一天。
  Future<void> _autoCheckUpdate() async {
    if (!SettingsStorage().autoCheckUpdate) return;
    if (!autoUpdateCheckDue(SettingsStorage().lastAutoUpdateCheckDay, DateTime.now())) return;
    await Future<void>.delayed(const Duration(seconds: 3));
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final day = localDayKey(DateTime.now());
    if (await checkForUpdatesAndNotify(context, userTriggered: false)) {
      SettingsStorage().lastAutoUpdateCheckDay = day;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS) {
      DesktopWindow.instance.removeListener(this);
    }
    super.dispose();
  }

  // 记住窗口的位置和尺寸（拖完、改完大小、最大化和还原时），下次照着开。
  // 最大化时只记「是最大化的」，位置和尺寸留着还原以后的那一份
  @override
  void onWindowFocus() {
    unawaited(ReducedMotion.instance.refresh());
    if (io.Platform.isMacOS) {
      unawaited(AutoStartService.instance.refresh());
    }
  }

  @override
  void onWindowMoved() => saveWindowBoundsSoon();

  @override
  void onWindowResized() => saveWindowBoundsSoon();

  @override
  void onWindowMaximize() => saveWindowBoundsSoon();

  @override
  void onWindowUnmaximize() => saveWindowBoundsSoon();

  // 隐藏启动时推迟的最大化：窗口第一次显示出来时（托盘的「显示窗口」、第二个实例唤醒、Dock 点击）做一次。
  @override
  void onWindowShown() {
    if (!_maximizeOnFirstShow) return;
    _maximizeOnFirstShow = false;
    DesktopWindow.instance.maximize();
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if ((io.Platform.isMacOS || io.Platform.isWindows || io.Platform.isLinux) &&
        !TrayService.instance.isQuitting) {
      await ExitProxyService.instance.stopIfConfigured();
    }
    return AppExitResponse.exit;
  }

  @override
  void onWindowClose() async {
    // 先记一次位置：Win+方向键贴边不发 moved / resized 事件，不在这里记就丢了
    saveWindowBounds();
    // 每次现读设置,切换开关无需重启即生效。
    // 托盘未就绪时不能隐藏(否则窗口消失后无托盘可恢复),走直接退出降级。
    if (SettingsStorage().minimizeToTray && TrayService.instance.isReady) {
      await TrayService.instance.hideWindow();
    } else {
      await TrayService.instance.quit();
    }
  }

  @override
  Widget build(BuildContext context) => isDesktopPlatform
      ? ReducedMotionScope(motion: ReducedMotion.instance, child: Builder(builder: _build))
      : _build(context);

  Widget _build(BuildContext context) {
    // 主题/语言由 SettingsCubit 驱动（原 themeProvider / localeProvider）
    final settings = context.watch<SettingsCubit>().state;
    // 根级内核错误监听：异常停止 / 命令失败时统一弹 SnackBar（不弹的几种情况见 VpnErrorListener）
    // TV 用同一套色调，根部换成 TV 自己的（不按手机的宽度放大，按电视的画布放大）
    final isTv = TvDetectService.instance.isTv;
    final themes = themesFor(isTv: isTv);
    return VpnErrorListener(
      child: MaterialApp.router(
        themeAnimationDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.tone,
        scaffoldMessengerKey: scaffoldMessengerKey,
        scrollBehavior: const AppScrollBehavior(),
        onGenerateTitle: (context) => S.of(context).appTitle,
        theme: themes.$1,
        darkTheme: themes.$2,
        themeMode: settings.themeMode,
        locale: settings.locale,
        localizationsDelegates: [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: S.supportedLocales,
        routerConfig: AppRouter().router,
        builder: (context, child) {
          // builder 内 context 处于 MaterialApp 之下,可拿到 localizations。
          // locale 变化时 MyApp 重建,顺带刷新托盘 tooltip/菜单文案和安卓通知栏的文字。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            TrayService.instance.localize(S.of(context));
            unawaited(MacDesktopChannel.instance.setMenuTitles(macMenuTitles(S.of(context))));
            syncNotificationLabels(S.of(context));
          });
          if (isTv) return TvRoot(child: child!);
          // 整套界面有「未连接」和「已连接」两组色调：连上或断开时在这里切换，
          // AnimatedTheme 负责让所有颜色渐变过去。
          final connected = context.select<VpnBloc, bool>(
            (bloc) => bloc.state.proxyState is ProxyStarted,
          );
          // 手机宽度下整套界面按屏宽等比放大，比例和设计稿（340 宽）一致
          return DesignScale(
            child: AnimatedTheme(
              data: appTheme(
                Theme.of(context).brightness,
                connected: connected,
                // 鼠标操作的平台上汉字写明用哪个字体：繁体界面用繁体的系统字体
                traditional: isDesktopPlatform && DesktopLook.usesTraditionalHan(Localizations.localeOf(context)),
              ),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.tone,
              // 系统的状态栏和导航栏跟着页面的明暗和底色走（二级页面也一样）
              child: Builder(
                builder: (context) {
                  final dark = Theme.of(context).brightness == Brightness.dark;
                  final icons = dark ? Brightness.light : Brightness.dark;
                  return AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle(
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: icons,
                      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                      systemNavigationBarColor: AppTone.of(context).page,
                      systemNavigationBarIconBrightness: icons,
                      systemNavigationBarContrastEnforced: false,
                    ),
                    // 桌面上按 Esc 返回上一页
                    // 托盘菜单跟着连接状态走（手机上什么都不做）
                    child: TrayBinding(
                      // 桌面上连上就开始收日志
                      child: DesktopLogBinding(
                        // 只在鼠标操作的平台：手机和平板接了键盘时 Esc 仍是原来的行为
                        // 窗口顶上那一条包在所有页面外面（二级页面也在导航器里，都在它下面），
                        // 底色又在它外面
                        child: isDesktopPlatform
                            ? WindowWash(
                                child: WindowCaptionBar(
                                  child: EscToBack(navigatorKey: navigatorKey, child: child!),
                                ),
                              )
                            : ColoredBox(color: AppTone.of(context).page, child: child!),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

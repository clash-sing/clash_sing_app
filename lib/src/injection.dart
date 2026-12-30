import 'dart:io';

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
import 'package:clash_sing_app/src/common/background_subscription_update.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:clash_sing_app/src/storage/db/app_database.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:get_it/get_it.dart';

/// 全局服务定位器（get_it），统一用 `sl<T>()` 取用。
final sl = GetIt.instance;

/// 依赖装配入口：按迁移进度逐步注册 Storage / Service / Cubit。
void initDependencies() {
  // 插件门面：所有调用最终委托给 FlutterSingBoxPlatform.instance，
  // 注册为单例便于 VpnBloc / Service 统一注入。
  sl.registerLazySingleton<FlutterSingBox>(() => FlutterSingBox());

  // 订阅自动更新调度器：周期轮询 + 生命周期补齐（实现见 subscription_auto_updater.dart）
  sl.registerLazySingleton<SubscriptionAutoUpdater>(
    () => SubscriptionAutoUpdater(
      scheduleNext: Platform.isAndroid ? scheduleBackgroundUpdate : null,
      catchUp: Platform.isAndroid ? catchUpWithBackground : null,
    ),
  );

  // SQLite 全局数据库单例:订阅/追加规则/选中态三表,访问即连接与建表。
  sl.registerLazySingleton<AppDatabase>(() => AppDatabase.instance);

  // 订阅档案仓库:profiles 行 CRUD + 选中态维护,构造触发首次缓存加载
  // (启动链 await 其 ready 后,同步读即最新数据)。
  sl.registerLazySingleton<ProfileRepository>(() => ProfileRepository());

  // 附加规则仓库:append_rules 全局层 + 每订阅层统一操作,同款 ready 语义。
  sl.registerLazySingleton<AppendRuleRepository>(() => AppendRuleRepository());

  // 内核状态中枢：app 根单例，订阅内核流并集中暴露命令入口。
  sl.registerLazySingleton<VpnBloc>(
    () => VpnBloc(
      singBox: sl<FlutterSingBox>(),
      whyNotStart: () async =>
          sl<FlutterSingBox>().kernelFilesError ?? await MergeSingboxConfig.missingInbound(),
    ),
  );

  // 应用设置中枢：主题与语言（原 ThemeNotifier / LocaleNotifier 合并）。
  sl.registerLazySingleton<SettingsCubit>(() => SettingsCubit());

  // 订阅选择中枢：承接原 StateWrapperVM 的选中订阅职责。
  sl.registerLazySingleton<ProfileCubit>(() => ProfileCubit());

  // 全局设置中枢：User-Agent / 测试 URL / 代理模式 / mixed 端口。
  sl.registerLazySingleton<GlobalSettingsCubit>(() => GlobalSettingsCubit());

  // 订阅条目缓存：替代原 family provider，跨页共享 Profile + SingBox。
  sl.registerLazySingleton<SubscriptionItemCubit>(() => SubscriptionItemCubit());

  // 代理组派生状态：订阅 VpnBloc / ProfileCubit / SubscriptionItemCubit。
  sl.registerLazySingleton<GroupCubit>(() => GroupCubit());

  // 首页代理组派生状态。
  sl.registerLazySingleton<HomeProxiesCubit>(() => HomeProxiesCubit());

  // 代理页派生状态。
  sl.registerLazySingleton<ProxiesCubit>(() => ProxiesCubit());

  // 订阅列表中枢。
  sl.registerLazySingleton<SubsCubit>(() => SubsCubit());

  // 首页 IP 信息中枢。
  sl.registerLazySingleton<HomeConnectCubit>(
    () => HomeConnectCubit(
      loader: IpApi(
        route: () => exitIpRoute(connected: sl<VpnBloc>().state.proxyState is ProxyStarted),
      ).getIpInfo,
    ),
  );

  // Windows 系统服务中枢。
  sl.registerLazySingleton<WindowsServiceCubit>(() => WindowsServiceCubit());
}

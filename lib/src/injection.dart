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
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:get_it/get_it.dart';

/// 全局服务定位器，与 fff_vpn 保持一致的 `sl<T>()` 取用方式。
final sl = GetIt.instance;

/// 依赖装配入口：按迁移进度逐步注册 Storage / Service / Cubit。
void initDependencies() {
  // 插件门面：所有调用最终委托给 FlutterSingBoxPlatform.instance，
  // 注册为单例便于 VpnBloc / Service 统一注入。
  sl.registerLazySingleton<FlutterSingBox>(() => FlutterSingBox());

  // 内核状态中枢：app 根单例，订阅内核流并集中暴露命令入口。
  sl.registerLazySingleton<VpnBloc>(
    () => VpnBloc(singBox: sl<FlutterSingBox>()),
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
  sl.registerLazySingleton<HomeConnectCubit>(() => HomeConnectCubit());

  // Windows 系统服务中枢。
  sl.registerLazySingleton<WindowsServiceCubit>(() => WindowsServiceCubit());
}

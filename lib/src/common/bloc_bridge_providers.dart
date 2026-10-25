import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 迁移过渡桥接：把 Bloc/Cubit 状态暴露为 riverpod provider，供尚未 Cubit 化
/// 的 ViewModel 以 `ref.watch` 保持响应式（单一真相仍在 Bloc/Cubit）。
///
/// 背景：阶段 1 将 VM 内的 `ref.watch(stateWrapperVMProvider)` 改为
/// `sl<..>().state` 后失去响应式更新（proxyState / profileId 变化时 VM 不重算）。
/// 本文件用 StreamProvider 桥接恢复该语义；VM 统一用
/// `ref.watch(xxx).value ?? sl<..>().state` 取初值 + 后续更新。
///
/// TODO(迁移): riverpod 清场（Task 19）时随 ViewModel 一起删除。
final vpnProxyStateProvider = StreamProvider<ProxyState>((ref) {
  return sl<VpnBloc>().stream.map((s) => s.proxyState).distinct();
});

final selectedProfileIdProvider = StreamProvider<int>((ref) {
  return sl<ProfileCubit>().stream.map((s) => s.profileId).distinct();
});

final vpnGroupsProvider = StreamProvider<List<ClientGroup>?>((ref) {
  return sl<VpnBloc>().stream.map((s) => s.groups).distinct();
});

final vpnClashModeProvider = StreamProvider<ClientClashMode?>((ref) {
  return sl<VpnBloc>().stream.map((s) => s.clashMode).distinct();
});

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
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
/// 注意：Bloc/Cubit 的 stream 不重放当前状态，故每个 provider 先 yield 当前值
/// 再转发后续变化，避免首帧后状态不再变化时 VM 停在空值。
///
/// TODO(迁移): riverpod 清场（Task 19）时随 ViewModel 一起删除。
final vpnProxyStateProvider = StreamProvider<ProxyState>((ref) async* {
  final bloc = sl<VpnBloc>();
  yield bloc.state.proxyState;
  yield* bloc.stream.map((s) => s.proxyState).distinct();
});

final selectedProfileIdProvider = StreamProvider<int>((ref) async* {
  final cubit = sl<ProfileCubit>();
  yield cubit.state.profileId;
  yield* cubit.stream.map((s) => s.profileId).distinct();
});

final vpnGroupsProvider = StreamProvider<List<ClientGroup>?>((ref) async* {
  final bloc = sl<VpnBloc>();
  yield bloc.state.groups;
  yield* bloc.stream.map((s) => s.groups).distinct();
});

final vpnClashModeProvider = StreamProvider<ClientClashMode?>((ref) async* {
  final bloc = sl<VpnBloc>();
  yield bloc.state.clashMode;
  yield* bloc.stream.map((s) => s.clashMode).distinct();
});

/// 订阅条目缓存（替代原 family provider `subscriptionItemVMProvider(id)`）。
final subscriptionItemsProvider =
    StreamProvider<Map<int, SubscriptionItemEntry>>((ref) async* {
      final cubit = sl<SubscriptionItemCubit>();
      yield cubit.state.items;
      yield* cubit.stream.map((s) => s.items).distinct();
    });

/// 代理组派生状态（替代原 `groupVMProvider`）。
final groupStateProvider = StreamProvider<GroupState>((ref) async* {
  final cubit = sl<GroupCubit>();
  yield cubit.state;
  yield* cubit.stream;
});

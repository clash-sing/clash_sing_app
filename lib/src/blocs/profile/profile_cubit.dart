import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'profile_state.dart';

/// 订阅选择中枢：承接原 StateWrapperVM 的「选中订阅」职责。
///
/// VPN 运行状态由 [VpnBloc] 统一持有，本 Cubit 只在配置变化后按运行状态
/// 触发内核重载/停止（对齐 fff_vpn 的 Cubit 间协作模式）。
class ProfileCubit extends Cubit<ProfileState> {
  final VpnBloc _vpnBloc;

  ProfileCubit({VpnBloc? vpnBloc, int? initialProfileId})
    : _vpnBloc = vpnBloc ?? sl<VpnBloc>(),
      super(
        ProfileState(
          // initialProfileId 仅测试注入（绕开对 sl<ProfileRepository> 的依赖：
          // 单测直接构造本 Cubit 时可先不注册仓库）。
          profileId: initialProfileId ?? _readSelectedProfileId(),
        ),
      );

  /// 读仓库选中行 id；无选中（空库 / 选中列为空）为 0。
  /// 依赖 [ProfileRepository] 已注册且 ready（启动链 await 后同步读即最新）。
  static int _readSelectedProfileId() =>
      sl<ProfileRepository>().selectedProfileId ?? 0;

  /// 切换选中订阅：持久化选中项、合并配置，运行中则重载内核。
  Future<void> select(int profileId) async {
    await sl<ProfileRepository>().selectProfile(profileId);
    emit(state.copyWith(profileId: profileId));
    await MergeSingboxConfig.merge();
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      _vpnBloc.add(const VpnReloadRequested());
    }
  }

  /// 删除当前选中订阅：保持原 StateWrapperVM 行为，运行中按需重载或停止。
  Future<void> deleteSelected() async {
    final repository = sl<ProfileRepository>();
    final selectedId = repository.selectedProfileId;
    final profile =
        selectedId == null ? null : repository.getProfile(selectedId);
    if (profile != null) {
      // 原行为：删除后仍保留原 profileId，仅重载配置。
      // TODO(迁移): 行为存疑待确认（删除后仍指向已删除的 profile）。
      await MergeSingboxConfig.merge();
      if (_vpnBloc.state.proxyState is ProxyStarted) {
        _vpnBloc.add(const VpnReloadRequested());
      }
      emit(state.copyWith(profileId: profile.id));
    } else {
      if (_vpnBloc.state.proxyState is ProxyStarted) {
        _vpnBloc.add(const VpnStopRequested());
      }
      emit(state.copyWith(profileId: 0));
    }
  }
}

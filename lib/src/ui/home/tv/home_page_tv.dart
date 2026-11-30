import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 首页：居中大开关 + 状态 + 当前订阅摘要。
///
/// 与手机版一致：启动前先请求通知权限（best-effort，被拒不阻断启动）。
/// VPN 授权对话框由系统在 startVpn 时弹出，D-pad 确认。
class HomePageTv extends StatelessWidget {
  const HomePageTv({super.key});

  @override
  Widget build(BuildContext context) {
    // select 精确订阅：仅 proxyState / profileId 变化重建，clientStatus 高频
    // 更新不触发本页重建（TV 焦点对重建敏感）。
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );
    final profileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    if (profileId <= 0) {
      // 无订阅：引导卡片，OK 键跳转订阅页
      return Center(
        child: TvCard(
          leading: const Icon(Icons.add_circle_outline, size: 40),
          onActivate: () => context.go(AppRouter.subs),
          child: Text(S.of(context).noSubscriptions),
        ),
      );
    }
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 状态文案（ProxyState 密封类，switch 模式匹配穷尽四态）
            Text(
              _stateText(context, proxyState),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 32),
            // 大开关：直径 200 的圆形按钮（复用 TvCard 的聚焦交互语义，自绘圆形）
            _PowerButton(state: proxyState),
            const SizedBox(height: 32),
            _SubSummary(profileId: profileId),
          ],
        ),
      ),
    );
  }

  String _stateText(BuildContext context, ProxyState state) => switch (state) {
    ProxyStopped() => S.of(context).tapToConnect,
    ProxyStarting() => S.of(context).connecting,
    ProxyStopping() => S.of(context).disconnecting,
    ProxyStarted() => S.of(context).connected,
  };
}

/// 大开关：直径 200 的圆形按钮。
///
/// stopped → `startVpn()`、started → `stopVpn()`，过渡态（starting/stopping）
/// 禁用（不可聚焦、不响应）；运行中绿色底，停止态半透明底；聚焦时外圈
/// primary 描边 + 放大（视觉规范见 [TvStyle]）。
class _PowerButton extends StatefulWidget {
  const _PowerButton({required this.state});

  final ProxyState state;

  @override
  State<_PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<_PowerButton> {
  final FocusNode _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  /// 过渡态（正在启动/停止）不可操作，方向遍历跳过
  bool get _interactive => switch (widget.state) {
    ProxyStopped() || ProxyStarted() => true,
    ProxyStarting() || ProxyStopping() => false,
  };

  Future<void> _activate() async {
    switch (widget.state) {
      case ProxyStopped():
        // 与手机端一致：先请求通知权限；返回值不接，权限被拒也照常启动
        await notificationPermissionChecker(context);
        if (!mounted) return;
        // 与手机端一致：Android 17 起本地网络权限也在连接前申请（best-effort）
        await localNetworkPermissionChecker(context);
        if (!mounted) return;
        // 与手机端一致：连接前检查订阅是否过期，超时/失败都放行
        await ensureSubscriptionFresh();
        if (!mounted) return;
        context.read<VpnBloc>().add(const VpnStartRequested());
      case ProxyStarted():
        context.read<VpnBloc>().add(const VpnStopRequested());
      case ProxyStarting() || ProxyStopping():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final focused = _node.hasFocus;
    final running = widget.state is ProxyStarted;
    // 过渡态用半透明 primaryContainer 提示「进行中」（同手机版连接中卡片）
    final Color background = running
        ? Colors.green
        : widget.state is ProxyStopped
        ? scheme.onSurface.withAlpha(128)
        : scheme.primaryContainer.withAlpha(128);
    return FocusableActionDetector(
      focusNode: _node,
      enabled: _interactive,
      // 焦点变化需手动重建子树，驱动放大/描边视觉刷新（同 TvCard）
      onFocusChange: (_) => setState(() {}),
      // 遥控器 OK 键在 Android 上映射为 Enter/Select；键盘测试用空格
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _activate(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 点击时顺带聚焦，与遥控器路径共享同一套聚焦视觉
        onTap: _interactive
            ? () {
                _node.requestFocus();
                _activate();
              }
            : null,
        child: AnimatedScale(
          scale: focused ? TvStyle.focusScale : 1.0,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            key: const ValueKey('tv-power-button'),
            duration: const Duration(milliseconds: 120),
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: background,
              border: focused
                  ? Border.all(
                      color: scheme.primary,
                      width: TvStyle.focusBorderWidth,
                    )
                  : Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                      width: 1,
                    ),
            ),
            child: Icon(
              Icons.power_settings_new,
              size: 80,
              color: scheme.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 当前订阅摘要：订阅名 + 已用/总量。
///
/// 数据来自 SubscriptionItemCubit 缓存；未加载/加载中/错误一律渲染占位 '--'，
/// 不得让错误冒泡（TV 首页始终可用）。
class _SubSummary extends StatelessWidget {
  const _SubSummary({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context) {
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
      (cubit) => cubit.state.items[profileId],
    );
    if (entry == null || entry.isLoading || entry.profile == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<SubscriptionItemCubit>().ensureLoaded(profileId);
        }
      });
      return const Text('--');
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          entry.profile!.name,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          '${entry.usedData == null ? '--' : BytesFormat.format(entry.usedData!)}'
          ' / '
          '${entry.totalData == null ? '--' : BytesFormat.format(entry.totalData!)}',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

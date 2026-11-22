import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 订阅页：所有订阅拼成一组，当前订阅是深蓝。
class SubsPageMobile extends StatelessWidget {
  const SubsPageMobile({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SubsCubit>().state;
    final l10n = S.of(context);
    final ids = state.profileIds;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Padding(
          // 标题栏每边比内容宽出 edgeInset（见 PageTitle）；列表自己补回来
          padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageTitle(
                title: l10n.subscriptions,
                // 一个订阅都没有时，添加的入口只留「还没有订阅」那一块
                actions: ids.isEmpty
                    ? const []
                    : [
                        _SyncAllButton(
                          // 和「…」里单个订阅的「更新订阅」分开叫
                          tooltip: l10n.syncAllSubscriptions,
                          // 失败的原因写在各自的条目里，不弹提示条；结束后给读屏说一句汇总
                          onTap: () => syncAllFromSubscriptionsPage(context, context.read<SubsCubit>(), l10n),
                        ),
                        RoundIconButton(
                          icon: CsIcons.add,
                          tooltip: l10n.addSubscription,
                          primary: true,
                          onTap: () => context.push(AppRouter.editSub),
                        ),
                      ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Builder(
                  builder: (context) {
                  // 鼠标操作的平台、一个订阅都没有：和节点页同一个空状态，按钮带字
                  if (ids.isEmpty && isDesktopPlatform) {
                    return EmptyAction(
                      title: l10n.noSubscriptionsYet,
                      tip: l10n.firstRunHint,
                      actionKey: const ValueKey('subs-add-subscription'),
                      actionLabel: l10n.addSubscription,
                      onAction: () => context.push(AppRouter.editSub),
                    );
                  }
                  final currentId = context.select<ProfileCubit, int>((c) => c.state.profileId);
                  // 换当前订阅时深蓝从旧的一块滑到新的一块
                  return SelectionSlide(
                    selectedId: currentId,
                    child: ListView.separated(
                  padding: EdgeInsets.fromLTRB(PageTitle.edgeInset, 0, PageTitle.edgeInset, barClearanceOf(context)),
                  itemCount: ids.isEmpty ? 1 : ids.length,
                  separatorBuilder: (context, index) => const SizedBox(height: Tiles.gap),
                  itemBuilder: (context, index) {
                    if (ids.isEmpty) return const NoSubscriptionTile();
                    final radius = tileRadius(index: index, count: ids.length);
                    return SelectionReveal(
                      id: ids[index],
                      key: ValueKey(ids[index]),
                      selected: ids[index] == currentId,
                      builder: (context, selected) => SubscriptionItem(
                        profileId: ids[index],
                        current: selected,
                        radius: radius,
                        onTap: () => requestSwitchSubscription(
                          context,
                          id: ids[index],
                          currentId: currentId,
                          name: sl<ProfileRepository>().getProfile(ids[index])?.name,
                          proxyState: context.read<VpnBloc>().state.proxyState,
                          select: context.read<SubsCubit>().select,
                        ),
                      ),
                    );
                  },
                    ),
                  );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 点了订阅页里的一块：不是当前订阅才换；要问的时候（见 [confirmSwitchSubscription]）
/// 答应了才换，取消就什么都不做。
Future<void> requestSwitchSubscription(
  BuildContext context, {
  required int id,
  required int currentId,
  required String? name,
  required ProxyState proxyState,
  required void Function(int id) select,
}) async {
  if (id == currentId) return;
  final ok = await confirmSwitchSubscription(context, name: name, proxyState: proxyState);
  if (ok) select(id);
}

/// 换当前订阅之前要不要问。连着（或正在连）的时候换订阅，内核马上重载，正在用的连接全断；
/// 订阅是一整块都能点，滚动时容易碰到，所以先问一句。没连的时候换了没有代价，不问。
///
/// 返回 true 表示可以换。
Future<bool> confirmSwitchSubscription(
  BuildContext context, {
  required String? name,
  required ProxyState proxyState,
}) async {
  if (proxyState is! ProxyStarted && proxyState is! ProxyStarting) return true;
  final l10n = S.of(context);
  final shown = name?.trim() ?? '';
  return showConfirmSheet(
    context,
    // 名字取不到（订阅刚被删、名字是空的）：不写成「切换到「」？」
    title: shown.isEmpty ? l10n.switchSubscriptionTitleNoName : l10n.switchSubscriptionTitle(shown),
    message: l10n.switchSubscriptionMessage,
    confirmLabel: l10n.switchAction,
  );
}

/// 「全部更新」：点一下图标转一圈（900ms），告诉人已经开始了。
class _SyncAllButton extends StatefulWidget {
  const _SyncAllButton({required this.tooltip, required this.onTap});

  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_SyncAllButton> createState() => _SyncAllButtonState();
}

class _SyncAllButtonState extends State<_SyncAllButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.spin);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RoundIconButton(
      icon: CsIcons.sync,
      tooltip: widget.tooltip,
      onTap: () {
        widget.onTap();
        if (!MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
      },
      child: RotationTransition(
        turns: _c.drive(Tween(begin: 0.0, end: -1.0).chain(CurveTween(curve: Motion.slide))),
        child: Icon(CsIcons.sync, size: 20, color: AppTone.of(context).ink),
      ),
    );
  }
}

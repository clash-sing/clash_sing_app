import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 订阅页：卡片列表（当前订阅是深蓝的整块，和手机一样）+ 操作菜单对话框 + Web 导入入口。
///
/// 从主屏的订阅行打开，按返回键回主屏。打开时焦点落在当前订阅上，按确认键弹出它的菜单；
/// 还没有订阅时只有末尾的 Web 导入一行，焦点落在它上面。
class SubsPageTv extends StatelessWidget {
  const SubsPageTv({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SubsCubit>().state;
    final currentId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).subscriptionManagement),
      body: ListView.builder(
        // 左右留出焦点框伸出去的地方；底部多留一些，最后一项拿到焦点时不贴着屏幕底边
        padding: const EdgeInsets.fromLTRB(TvStyle.pageX - 8, 0, TvStyle.pageX - 8, TvStyle.pageBottom),
        itemCount: state.profileIds.length + 1, // 末尾固定 Web 导入入口
        itemBuilder: (context, index) {
          if (index == state.profileIds.length) {
            return const _WebImportEntry();
          }
          final id = state.profileIds[index];
          return _SubCard(
            key: ValueKey('tv-sub-card-$id'),
            profileId: id,
            isCurrent: id == currentId,
          );
        },
      ),
    );
  }
}

/// Web 导入入口：面板色的一行，前面一个深蓝的圆形「+」（和手机「添加订阅」的样子一样）。
class _WebImportEntry extends StatelessWidget {
  const _WebImportEntry();

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TvCard(
      key: const ValueKey('tv-web-import-entry'),
      capsule: true,
      minHeight: 64,
      padding: const EdgeInsets.fromLTRB(12, 10, 24, 10),
      onActivate: () => context.push(AppRouter.tvWebImport),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: tone.sel),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(CsIcons.add, size: 24, color: tone.onSel),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              S.of(context).webImport,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: TvStyle.title, fontWeight: FontWeight.w700, color: tone.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// 订阅卡片：左边名称、节点数和上次更新，右边剩余流量和到期两格读数（和手机同一种读数）；
/// 当前订阅是深蓝的整块并写着「当前」，OK/点击打开操作菜单（设为当前 / 更新 / 删除；当前订阅不列「设为当前」）。
///
/// 当前标记与描边挂在卡片框架上，不依赖订阅数据；中部内容 provider
/// 依赖 MMKV / 文件系统，测试或数据缺失时 AsyncError/loading 一律渲染
/// 占位 '--'，不得让错误冒泡（同 TV 首页订阅摘要）。菜单在占位态仍可
/// 打开——数据损坏的订阅需要经「删除」恢复。
class _SubCard extends StatelessWidget {
  const _SubCard({super.key, required this.profileId, required this.isCurrent});

  final int profileId;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final card = TvCard(
      selected: isCurrent,
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
      onActivate: () => _showActionMenu(context),
      child: Builder(
        builder: (context) {
          final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
            (cubit) => cubit.state.items[profileId],
          );
          if (entry == null || entry.isLoading || entry.profile == null) {
            // 未加载 / 加载中 / 错误：触发懒加载并渲染占位
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                context.read<SubscriptionItemCubit>().ensureLoaded(profileId);
              }
            });
            return Row(
              children: [
                const Expanded(child: _Placeholder()),
                if (isCurrent) _CurrentTag(profileId: profileId),
              ],
            );
          }
          return _buildContent(context, entry);
        },
      ),
    );
    // 当前订阅是这一页的默认焦点
    return isCurrent ? TvDefaultFocus(child: card) : card;
  }

  /// data 态内容：左边名称、节点数和上次更新（更新中、更新失败写在下面），右边两格读数
  Widget _buildContent(BuildContext context, SubscriptionItemEntry data) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final profile = data.profile!;
    final ink = isCurrent ? tone.onSel : tone.ink;
    final mut = isCurrent ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    final summary = summarizeSubscription(
      usedBytes: data.usedData,
      totalBytes: data.totalData,
      expireAt: expiryDate(profile.expireAt),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: TvStyle.title, fontWeight: FontWeight.w700, color: ink, height: 1.3),
                    ),
                  ),
                  if (isCurrent) ...[const SizedBox(width: 10), _CurrentTag(profileId: profileId)],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.proxiesAndUpdated(
                  '${profile.outboundsCount ?? '--'}',
                  profile.lastUpdated?.formatToMinute() ?? '--',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: TvStyle.caption, color: mut),
              ),
              if (data.syncStatus != SyncStatus.success) ...[
                const SizedBox(height: 8),
                SyncNote(
                  status: data.syncStatus,
                  failure: data.failure,
                  color: mut,
                  badColor: isCurrent ? tone.slowOnSel : tone.bad,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          flex: 6,
          child: SubscriptionReadout(
            summary: summary,
            small: true,
            scale: 1.15,
            color: ink,
            mutedColor: mut,
            alarmColor: isCurrent ? tone.slowOnSel : tone.bad,
          ),
        ),
      ],
    );
  }

  /// 操作菜单对话框：设为当前（当前订阅不列）/ 更新 / 删除，激活即执行并关闭
  Future<void> _showActionMenu(BuildContext context) async {
    final name = context.read<SubscriptionItemCubit>().state.items[profileId]?.profile?.name;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        // 标题写是哪个订阅：菜单里的动作都是对它做的
        title: Text(name ?? '--', maxLines: 1, overflow: TextOverflow.ellipsis),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          // 焦点先落在最常用的那一项：当前订阅是「更新」（它已经是当前的，不列「设为当前」），
          // 别的订阅是「设为当前」
          children: [
            if (!isCurrent)
              TvListItem(
                autofocus: true,
                title: Text(S.of(dialogContext).setAsCurrent),
                onActivate: () {
                  Navigator.of(dialogContext).pop();
                  context.read<SubsCubit>().select(profileId);
                },
              ),
            TvListItem(
              autofocus: isCurrent,
              title: Text(S.of(dialogContext).syncSubscription),
              onActivate: () {
                Navigator.of(dialogContext).pop();
                // 内部自捕获异常并 SnackBar 提示，此处无需 await
                context.read<SubscriptionItemCubit>().sync(profileId);
              },
            ),
            TvListItem(
              // 删除写成红字（和手机菜单里的删除一样）
              title: Text(
                S.of(dialogContext).deleteSubscription,
                style: TextStyle(color: AppTone.of(dialogContext).bad),
              ),
              onActivate: () {
                Navigator.of(dialogContext).pop();
                context.read<SubsCubit>().delete(profileId);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 占位内容：loading / error 态渲染 '--'（卡片框架仍可聚焦，菜单可用）
class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    return Text('--', style: TextStyle(fontSize: TvStyle.title, color: AppTone.of(context).mut));
  }
}

/// 当前订阅名字后面的「当前」：深蓝块上一枚浅色的小胶囊（只是标记，不能聚焦）。
class _CurrentTag extends StatelessWidget {
  const _CurrentTag({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return DecoratedBox(
      key: ValueKey('tv-sub-card-current-$profileId'),
      decoration: BoxDecoration(
        color: tone.onSel.withValues(alpha: 0.2),
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(
          S.of(context).activeTag,
          style: TextStyle(fontSize: TvStyle.caption, fontWeight: FontWeight.w700, color: tone.onSel),
        ),
      ),
    );
  }
}

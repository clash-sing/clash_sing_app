import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 订阅页：卡片列表（当前订阅打勾）+ 操作菜单对话框 + Web 导入入口。
class SubsPageTv extends ConsumerWidget {
  const SubsPageTv({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(subsVMProvider);
    final currentId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).subscriptionManagement)),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.profileIds.length + 1, // 末尾固定 Web 导入入口
        itemBuilder: (context, index) {
          if (index == state.profileIds.length) {
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TvCard(
                key: const ValueKey('tv-web-import-entry'),
                onActivate: () => context.push(AppRouter.tvWebImport),
                child: Row(children: [
                  const Icon(Icons.add_circle_outline, size: 36),
                  const SizedBox(width: 16),
                  Text(S.of(context).webImport, style: Theme.of(context).textTheme.titleLarge),
                ]),
              ),
            );
          }
          final id = state.profileIds[index];
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _SubCard(
              key: ValueKey('tv-sub-card-$id'),
              profileId: id,
              isCurrent: id == currentId,
            ),
          );
        },
      ),
    );
  }
}

/// 订阅卡片：名称 + 用量行；当前订阅叠加 primary 描边与打勾标记，
/// OK/点击打开操作菜单（设为当前 / 更新 / 删除）。
///
/// 当前标记与描边挂在卡片框架上，不依赖订阅数据；中部内容 provider
/// 依赖 MMKV / 文件系统，测试或数据缺失时 AsyncError/loading 一律渲染
/// 占位 '--'，不得让错误冒泡（同 TV 首页订阅摘要）。菜单在占位态仍可
/// 打开——数据损坏的订阅需要经「删除」恢复。
class _SubCard extends ConsumerWidget {
  const _SubCard({super.key, required this.profileId, required this.isCurrent});

  final int profileId;
  final bool isCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return TvCard(
      onActivate: () => _showActionMenu(context, ref),
      child: DecoratedBox(
        // 当前订阅叠加 primary 描边（TvCard 自身底色不感知选中态）
        decoration: isCurrent
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(TvStyle.borderRadius - 4),
                border: Border.all(color: scheme.primary, width: 2),
              )
            : const BoxDecoration(),
        child: Row(
          children: [
            Expanded(
              child: Builder(
                builder: (context) {
                  final entry = context
                      .select<SubscriptionItemCubit, SubscriptionItemEntry?>(
                        (cubit) => cubit.state.items[profileId],
                      );
                  if (entry == null ||
                      entry.isLoading ||
                      entry.profile == null) {
                    // 未加载 / 加载中 / 错误：触发懒加载并渲染占位
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        context
                            .read<SubscriptionItemCubit>()
                            .ensureLoaded(profileId);
                      }
                    });
                    return const _Placeholder();
                  }
                  return _buildContent(context, entry);
                },
              ),
            ),
            if (isCurrent)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Icon(
                  Icons.check_circle,
                  key: ValueKey('tv-sub-card-current-$profileId'),
                  color: scheme.primary,
                  size: 28,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// data 态中部内容：订阅名 + 用量行（usedData/totalData 均为 null 时省略，
  /// 即手机端未上报用量的订阅）
  Widget _buildContent(BuildContext context, SubscriptionItemEntry data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          data.profile!.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (data.usedData != null || data.totalData != null) ...[
          const SizedBox(height: 8),
          Text(
            '${data.usedData == null ? '--' : BytesFormat.format(data.usedData!)}'
            ' / '
            '${data.totalData == null ? '--' : BytesFormat.format(data.totalData!)}',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ],
    );
  }

  /// 操作菜单对话框：设为当前 / 更新 / 删除，激活即执行并关闭
  Future<void> _showActionMenu(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TvListItem(
                title: Text(S.of(dialogContext).setAsCurrent),
                onActivate: () {
                  Navigator.of(dialogContext).pop();
                  ref.read(subsVMProvider.notifier).select(profileId);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TvListItem(
                title: Text(S.of(dialogContext).syncSubscription),
                onActivate: () {
                  Navigator.of(dialogContext).pop();
                  // 内部自捕获异常并 SnackBar 提示，此处无需 await
                  context.read<SubscriptionItemCubit>().sync(profileId);
                },
              ),
            ),
            TvListItem(
              title: Text(S.of(dialogContext).deleteSubscription),
              onActivate: () {
                Navigator.of(dialogContext).pop();
                ref.read(subsVMProvider.notifier).delete(profileId);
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
    return const Text('--', style: TextStyle(fontSize: 24));
  }
}

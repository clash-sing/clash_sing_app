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

/// TV 订阅页：卡片列表（当前订阅是深蓝的整块，和手机一样）+ 操作菜单对话框 + 末尾的「添加订阅」（打开 Web 导入页）。
///
/// 从主屏的订阅行打开，按返回键回主屏。打开时焦点落在当前订阅上，按确认键弹出它的菜单；
/// 还没有订阅时只有末尾的「添加订阅」一行，焦点落在它上面。
class SubsPageTv extends StatefulWidget {
  const SubsPageTv({super.key});

  @override
  State<SubsPageTv> createState() => _SubsPageTvState();
}

class _SubsPageTvState extends State<SubsPageTv> {
  /// 各订阅卡片的焦点，按订阅记：删掉一个订阅时要把焦点交给它旁边的那一项
  final Map<int, FocusNode> _cards = {};

  /// 「添加订阅」的焦点
  final FocusNode _add = FocusNode(debugLabel: 'tv-subs-add');

  FocusNode _cardNode(int id) => _cards.putIfAbsent(id, () => FocusNode(debugLabel: 'tv-sub-card-$id'));

  /// 删掉 [id] 之前把焦点交给它后面的那个订阅，没有后面的交给前面的，一个都不剩时交给「添加订阅」。
  /// 不这样做的话，拿着焦点的卡片被删掉以后焦点只剩在页面上，屏幕上看不到焦点，确认键也没有反应。
  void _focusNeighbourOf(int id) {
    final ids = context.read<SubsCubit>().state.profileIds;
    final index = ids.indexOf(id);
    if (index < 0) return;
    final neighbour = index + 1 < ids.length
        ? ids[index + 1]
        : index > 0
            ? ids[index - 1]
            : null;
    (neighbour == null ? _add : _cardNode(neighbour)).requestFocus();
  }

  @override
  void dispose() {
    for (final node in _cards.values) {
      node.dispose();
    }
    _add.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SubsCubit>().state;
    final currentId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    // 已经删掉的订阅：等这一帧把它的卡片拆掉以后再释放它的焦点
    final gone = _cards.keys.where((id) => !state.profileIds.contains(id)).toList();
    if (gone.isNotEmpty) {
      final nodes = [for (final id in gone) _cards.remove(id)!];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final node in nodes) {
          node.dispose();
        }
      });
    }
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).subscriptionManagement),
      // 订阅拼成一组拼块（和手机订阅页一样），「添加订阅」另成一组。
      // 不用按需建的列表：当前订阅是默认焦点，它在一屏以外时也要已经建好，焦点才落得上去
      body: ListView(
        // 底部多留一些，最后一项拿到焦点时不贴着屏幕底边
        padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.pageX, TvStyle.pageBottom),
        children: [
          if (state.profileIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: TvStyle.gap),
              child: TvTileColumn(tiles: [
                for (final id in state.profileIds)
                  (r) => _SubCard(
                        key: ValueKey('tv-sub-card-$id'),
                        profileId: id,
                        isCurrent: id == currentId,
                        radius: r,
                        focusNode: _cardNode(id),
                        beforeDelete: () => _focusNeighbourOf(id),
                      ),
              ]),
            ),
          TvTileColumn(tiles: [(r) => _WebImportEntry(radius: r, focusNode: _add)]),
        ],
      ),
    );
  }
}

/// 添加订阅（打开 Web 导入）：面板色的一行，前面一个深蓝的圆形「+」（和手机「添加订阅」的样子一样），
/// 下面一行写怎么加：用手机扫码。
class _WebImportEntry extends StatelessWidget {
  const _WebImportEntry({required this.radius, required this.focusNode});

  final BorderRadius radius;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TvCard(
      key: const ValueKey('tv-web-import-entry'),
      focusNode: focusNode,
      radius: radius,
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S.of(context).addSubscription,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: TvStyle.title, height: 1.3, fontWeight: FontWeight.w700, color: tone.ink),
                ),
                Text(
                  S.of(context).tvAddByPhone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: TvStyle.label, color: tone.mut),
                ),
              ],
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
  const _SubCard({
    super.key,
    required this.profileId,
    required this.isCurrent,
    required this.radius,
    required this.focusNode,
    required this.beforeDelete,
  });

  final int profileId;
  final bool isCurrent;
  final BorderRadius radius;
  final FocusNode focusNode;

  /// 确认删除以后、真正删掉之前调用：把焦点交给旁边的那一项
  final VoidCallback beforeDelete;

  @override
  Widget build(BuildContext context) {
    final card = TvCard(
      focusNode: focusNode,
      selected: isCurrent,
      radius: radius,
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
    return TvDefaultFocus(enabled: isCurrent, child: card);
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

  /// 操作菜单对话框：设为当前（当前订阅不列）/ 更新 一组，删除单独一组；激活即执行并关闭。
  /// 删除不能撤销，选了以后再确认一次（和手机一样）。
  Future<void> _showActionMenu(BuildContext context) async {
    final name = context.read<SubscriptionItemCubit>().state.items[profileId]?.profile?.name;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final l10n = S.of(dialogContext);
        return AlertDialog(
          // 标题写是哪个订阅：菜单里的动作都是对它做的
          title: Text(name ?? '--', maxLines: 1, overflow: TextOverflow.ellipsis),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              // 焦点先落在最常用的那一项：当前订阅是「更新」（它已经是当前的，不列「设为当前」），
              // 别的订阅是「设为当前」
              children: [
                TvTileColumn(tiles: [
                  if (!isCurrent)
                    (r) => TvListItem(
                          autofocus: true,
                          radius: r,
                          title: Text(l10n.setAsCurrent),
                          onActivate: () {
                            Navigator.of(dialogContext).pop();
                            context.read<SubsCubit>().select(profileId);
                          },
                        ),
                  (r) => TvListItem(
                        autofocus: isCurrent,
                        radius: r,
                        title: Text(l10n.syncSubscription),
                        onActivate: () {
                          Navigator.of(dialogContext).pop();
                          // 内部自捕获异常并 SnackBar 提示，此处无需 await
                          context.read<SubscriptionItemCubit>().sync(profileId);
                        },
                      ),
                ]),
                const SizedBox(height: TvStyle.gap),
                TvTileColumn(tiles: [
                  (r) => TvListItem(
                        radius: r,
                        // 删除写成红字（和手机菜单里的删除一样）
                        title: Text(l10n.deleteSubscription, style: TextStyle(color: AppTone.of(dialogContext).bad)),
                        onActivate: () {
                          Navigator.of(dialogContext).pop();
                          _confirmDelete(context, name);
                        },
                      ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 删除前再确认一次（文案和手机的确认框相同）。焦点先落在「取消」上：
  /// 连按两下确认键不会把订阅删掉。
  Future<void> _confirmDelete(BuildContext context, String? name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = S.of(dialogContext);
        return AlertDialog(
          title: Text(l10n.confirmDelete),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.confirmDeleteMsg(name ?? '--'),
                  style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: AppTone.of(dialogContext).ink),
                ),
                const SizedBox(height: TvStyle.gap),
                TvTileColumn(tiles: [
                  (r) => TvListItem(
                        autofocus: true,
                        radius: r,
                        title: Text(l10n.cancel),
                        onActivate: () => Navigator.of(dialogContext).pop(false),
                      ),
                ]),
                // 和菜单一样，「删除」单独一块
                const SizedBox(height: TvStyle.gap),
                TvTileColumn(tiles: [
                  (r) => TvListItem(
                        radius: r,
                        title: Text(l10n.delete, style: TextStyle(color: AppTone.of(dialogContext).bad)),
                        onActivate: () => Navigator.of(dialogContext).pop(true),
                      ),
                ]),
              ],
            ),
          ),
        );
      },
    );
    if (ok != true || !context.mounted) return;
    beforeDelete();
    context.read<SubsCubit>().delete(profileId);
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

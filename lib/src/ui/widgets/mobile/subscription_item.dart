import 'package:flutter/semantics.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/storage/db/db.dart' show ProfileEntry;
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show SkippedOutbound;
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 订阅页里的一个订阅。整块能点：点它把它设为当前订阅。
///
/// 触控的平台：一张上下几层的块，当前订阅是深蓝；更新、编辑、订阅主页、删除收在右上角的「…」里。
/// 鼠标操作的平台：一行，当前订阅是面板色的底加深蓝粗体的名字；行尾是更新、编辑、更多三颗键，
/// 「更多」在旁边弹出菜单。
class SubscriptionItem extends StatelessWidget {
  const SubscriptionItem({
    required this.profileId,
    this.current,
    this.radius = const BorderRadius.all(Radius.circular(Tiles.outer)),
    this.onTap,
    super.key,
  });

  final int profileId;

  /// 画成「当前订阅」还是普通的样子。不给时按实际的当前订阅来。
  /// 订阅页换当前订阅时新旧两种样子要同时各画一份（见 `SelectionReveal`），所以由外面指定。
  final bool? current;
  final BorderRadius radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final selectedProfileId = context.select<ProfileCubit, int>((cubit) => cubit.state.profileId);
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
      (cubit) => cubit.state.items[profileId],
    );
    if (entry == null || entry.isLoading || entry.profile == null) {
      // 未加载 / 加载中 / 错误：触发懒加载并渲染占位（与原 AsyncValue 分支一致）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.read<SubscriptionItemCubit>().ensureLoaded(profileId);
      });
      return const SizedBox.shrink();
    }
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final profile = entry.profile!;
    final current = this.current ?? selectedProfileId == profileId;
    // 深蓝底上的字反白。鼠标操作的平台不画深蓝的整块（见下面那个分支），这里恒为假
    final onDark = current && !isDesktopPlatform;
    final ink = onDark ? tone.onSel : tone.ink;
    final mut = onDark ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    final summary = summarizeSubscription(
      usedBytes: entry.usedData,
      totalBytes: entry.totalData,
      expireAt: expiryDate(profile.expireAt),
    );
    // 失败行在不在：失败了，或者失败以后正在重试（这期间不收起）
    final busy = entry.syncStatus == SyncStatus.loading;
    final failed = entry.syncStatus == SyncStatus.error || (busy && entry.failure != null);
    final action = syncFailureActionFor(
      entry.failure,
      localFile: isLocalFileSubscription(profile.url),
    );
    final actionLabel = syncFailureActionLabel(l10n, action);
    final tail = l10n.proxiesAndUpdated(
      '${profile.outboundsCount ?? '--'}',
      // lastUpdated 为 DateTime?，空值兜底 '--'
      // 到分钟就够了
      profile.lastUpdated?.formatToMinute() ?? '--',
    );
    // 更新失败的那一行：原因和下一步
    final failureRow = Row(
              key: const ValueKey('subscription_failure'),
              children: [
                // 失败的标志（和主页订阅块里的一样）
                ExcludeSemantics(
                  child: Icon(CsIcons.syncProblem, size: 14, color: onDark ? tone.slowOnSel : tone.bad),
                ),
                const SizedBox(width: 4),
                Expanded(
                  // 读屏：原因已经在这一块的一句话名称里
                  child: ExcludeSemantics(
                    child: Text(
                      syncFailedText(l10n, entry.failure, nodes: entry.failureNodes),
                      // 最多两行：英文、字号调大时一行放不下，被截掉的不能是原因。
                      // 节点不能用的那一类不设上限：原因在节点名后面，名字长了，几行都可能被它占满
                      //（名字最多写两个，见 syncFailureLabel）
                      maxLines: entry.failure == SyncFailure.nodesRejected ? null : 2,
                      overflow: entry.failure == SyncFailure.nodesRejected ? null : TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        // 深蓝底上用选中态的红（对比度有测试守着）
                        color: onDark ? tone.slowOnSel : tone.bad,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // 下一步跟着原因走：重试有用的才是「重试」。可点的范围是 48（这一行的高度），
                // 看得见的胶囊高 32，上下各 8 正好是它和上一行、和块底之间的距离
                Capsule(
                  key: const ValueKey('subscription_failure_action'),
                  bodyKey: const ValueKey('subscription_failure_capsule'),
                  size: CapsuleSize.action,
                  // 这一行的高度写死 48：胶囊不跟着系统字号长高，字号另外封顶
                  grow: false,
                  // 和右上角「…」同一种底：普通块上是淡淡的一层，深蓝块上稍亮
                  color: ink.withValues(alpha: onDark ? 0.2 : 0.08),
                  semanticLabel: '$actionLabel${l10n.a11ySeparator}${profile.name}',
                  onTap: busy ? null : () => _act(context, action, profileId, l10n),
                  child: CapsuleLabel(
                    actionLabel,
                    size: CapsuleSize.action,
                    maxScale: 1.3,
                    // 重试期间变淡：正在重试，不能再点
                    color: ink.withValues(alpha: busy ? 0.4 : 1),
                  ),
                ),
              ],
            );
    // 导入时跳过的节点：一行次要色的小字和「查看」，和失败行同样的高度和节奏
    final skippedLine = _SkippedLine(
      skipped: entry.skipped,
      ink: ink,
      mut: mut,
      capsuleColor: ink.withValues(alpha: onDark ? 0.2 : 0.08),
      profileName: profile.name,
    );
    // 鼠标操作的平台：一个订阅是一行。名字和一行小字在左，用量在中间，行尾三颗小键
    //（更新、编辑、更多）。不是一张上下几层的卡片
    if (isDesktopPlatform) {
      Widget key(String id, IconData icon, String tip, VoidCallback onTap) => RoundIconButton(
        key: ValueKey(id),
        icon: icon,
        tooltip: tip,
        size: 28,
        color: ink.withValues(alpha: 0),
        iconColor: ink,
        onTap: onTap,
      );
      // 右键：和行尾「…」同一份菜单
      return ContextMenuRegion(
        items: subscriptionMenuItems(context, profileId),
        child: Tile(
        radius: radius,
        color: tone.card,
        solid: current,
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        selected: current,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Semantics(
                    label: subscriptionSpoken(
                      l10n,
                      name: profile.name,
                      current: current,
                      sync: entry.syncStatus,
                      failure: entry.failure,
                      failureNodes: entry.failureNodes,
                      summary: summary,
                      tail: tail.replaceAll(' · ', l10n.a11ySeparator),
                    ),
                    child: ExcludeSemantics(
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
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                                    color: current ? tone.sel : tone.ink,
                                  ),
                                ),
                              ),
                              if (current) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                  decoration: ShapeDecoration(shape: const StadiumBorder(), color: tone.sel),
                                  child: Text(
                                    l10n.activeTag,
                                    style: TextStyle(fontSize: AppType.s10, fontWeight: FontWeight.w700, color: tone.onSel),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(tail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: tone.mut)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 4,
                  child: ExcludeSemantics(
                    child: SubscriptionReadout(
                      small: true,
                      color: tone.ink,
                      mutedColor: tone.mut,
                      alarmColor: tone.bad,
                      summary: summary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (busy)
                  ExcludeSemantics(
                    // 和三颗键占的地方一样宽：更新开始、结束时前面的读数不跳
                    child: SizedBox(
                      width: 3 * pointerExtent(48),
                      height: 28,
                      child: Center(
                        child: SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: tone.ink),
                        ),
                      ),
                    ),
                  )
                else ...[
                  key(
                    'subscription_sync',
                    CsIcons.sync,
                    '${l10n.syncSubscription}${l10n.a11ySeparator}${profile.name}',
                    () => syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), profileId, l10n),
                  ),
                  key(
                    'subscription_edit',
                    CsIcons.edit,
                    '${l10n.editSubscription}${l10n.a11ySeparator}${profile.name}',
                    () => context.push(
                      AppRouter.editSub.replaceFirst(':id', profileId.toString()),
                      extra: AppRouter.fromSubscriptionsPage,
                    ),
                  ),
                  key(
                    'subscription_more',
                    CsIcons.moreHoriz,
                    l10n.a11yMoreActionsFor(profile.name),
                    () => showSubscriptionMenu(context, profileId),
                  ),
                ],
              ],
            ),
            Unfold(open: failed, child: failureRow),
            skippedLine,
          ],
        ),
        ),
      );
    }
    return Tile(
      radius: radius,
      color: onDark ? tone.sel : tone.card,
      // 下边只留 6：最后一行和块底之间的 14 由最下面的那道 8 的缝补上（见失败行那里）
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 6),
      selected: current,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                // 读屏：整块读成一句话，挂在名字这一段上；下面的读数和小字不再各读一遍。
                // 不用 Tile 的 semanticLabel：它会把右上角的「…」按钮一起吃掉
                child: Semantics(
                  label: subscriptionSpoken(
                    l10n,
                    name: profile.name,
                    current: current,
                    sync: entry.syncStatus,
                    failure: entry.failure,
                    failureNodes: entry.failureNodes,
                    summary: summary,
                    tail: tail.replaceAll(' · ', l10n.a11ySeparator),
                  ),
                  child: ExcludeSemantics(
                child: Row(
                  children: [
                  Flexible(
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink),
                    ),
                  ),
                  if (current) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: ShapeDecoration(shape: const StadiumBorder(), color: ink.withValues(alpha: 0.2)),
                      child: CjkLift(
                        text: l10n.activeTag,
                        fontSize: AppType.s11,
                        child: Text(l10n.activeTag, style: TextStyle(fontSize: AppType.s11, fontWeight: FontWeight.w700, color: ink)),
                      ),
                    ),
                  ],
                  ],
                ),
                  ),
                ),
              ),
              if (entry.syncStatus == SyncStatus.loading)
                // 「正在更新订阅」已经在这一块的读屏名称里
                ExcludeSemantics(
                // 和平时那颗「…」键占的地方一样大（48）：更新开始、结束时这一块的高度不跳
                child: SizedBox(
                  width: pointerExtent(48),
                  height: pointerExtent(48),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: ink),
                    ),
                  ),
                ),
                )
              else
                RoundIconButton(
                  key: const ValueKey('subscription_more'),
                  // 更新失败时这里仍是「…」：点它打开的是菜单，换成别的图标会让人以为是「重新同步」。
                  // 失败的标志在下面那一行红字前面
                  icon: CsIcons.moreHoriz,
                  // 每个订阅各有一颗：名称里带订阅名，分得清是谁的
                  tooltip: l10n.a11yMoreActionsFor(profile.name),
                  size: 28,
                  color: ink.withValues(alpha: onDark ? 0.2 : 0.08),
                  iconColor: ink,
                  onTap: () => showSubscriptionMenu(context, profileId),
                ),
            ],
          ),
          ExcludeSemantics(
            child: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SubscriptionReadout(
              small: true,
              color: ink,
              mutedColor: mut,
              alarmColor: onDark ? tone.slowOnSel : tone.bad,
              summary: summary,
            ),
          ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Text(
            tail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: mut),
          ),
          ),
          // 更新失败：原因写在这一块里，留到下一次成功。提示条几秒就走了，走了以后页面上
          // 要有东西告诉人刚才发生过什么、现在能做什么
          // 点了「重试」、还在更新的这段时间里这一行不收起：收起再展开，条目的高度来回跳，
          // 「重试」还会从手指底下消失。这期间动作不能再点
          Unfold(
            open: failed,
            child: failureRow,
          ),
          skippedLine,
          // 没有失败行（和跳过节点的那一行）时，最后一行字和块底之间的这 8（加上内边距的 6 是 14）。
          // 这两行出现时它收起来：它们自己上下各带 8，胶囊到块底仍是 14，条目不会多出一截松松的留白
          Unfold(open: !failed && entry.skipped.isEmpty, child: const SizedBox(height: 8)),
        ],
      ),
    );
  }

  /// 失败行右边那颗键做什么。
  void _act(BuildContext context, SyncFailureAction action, int profileId, S l10n) {
    switch (action) {
      case SyncFailureAction.retry:
        syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), profileId, l10n);
      case SyncFailureAction.edit:
        // 说明是从订阅页进去的：保存后那一次更新失败时不弹提示条（条目里有这一行）
        context.push(AppRouter.editSub.replaceFirst(':id', profileId.toString()), extra: AppRouter.fromSubscriptionsPage);
      case SyncFailureAction.certificate:
        // 去这个订阅自己的「跳过证书校验」：打开编辑页并滚到那一节
        context.push(
          AppRouter.editSub.replaceFirst(':id', profileId.toString()),
          extra: AppRouter.fromSubscriptionsPageCertificate,
        );
    }
  }
}

/// 在页面上手动更新一个订阅（订阅页菜单里的「更新订阅」、失败行的「重试」；主页上失败那一行的「重试」）。
///
/// 失败不弹提示条：发起的地方自己留着一行「更新失败：原因」，再弹同一句话是重复。
/// 成功时画面上没有别的提示，失败时除了条目里那一行也没有别的提示，所以各给读屏播报一句。
///
/// 这个订阅正在更新时不再多抓一次，加入在途的那一次（排着编辑保存后的重抓时加入重抓，告诉的是重抓的结果）。
/// 那一次已经登记过结果（页面发起的；「更新全部」发起的，它结束后说一句汇总）就不再登记；没有登记过
/// （自动更新、编辑保存后的重抓，它们不播报）就登记一次：一次更新只告诉一次结果。
///
/// 返回这一次更新成没成功（主页上「更新订阅」更新好了要接着连接）。
Future<bool> syncFromSubscriptionsPage(BuildContext context, SubscriptionItemCubit cubit, int profileId, S l10n) {
  final view = View.of(context);
  final direction = Directionality.of(context);
  final done = cubit.sync(profileId, toast: false);
  if (!cubit.claimResult(profileId, done)) return done;
  done.then((ok) {
    final entry = cubit.state.entryOf(profileId);
    SemanticsService.sendAnnouncement(
      view,
      ok ? l10n.a11ySyncDone : syncFailedText(l10n, entry?.failure, nodes: entry?.failureNodes ?? const []),
      direction,
    );
  });
  return done;
}

/// 在订阅页上更新全部订阅（标题栏的「更新全部」）。
///
/// 失败的原因写在各自的条目里，不弹提示条。全部结束后给读屏播报一句汇总，
/// 不是每个订阅各播一句（几个订阅连着播，后一句会打断前一句）。
void syncAllFromSubscriptionsPage(BuildContext context, SubsCubit cubit, S l10n) {
  final view = View.of(context);
  final direction = Directionality.of(context);
  cubit.syncAll(toast: false).then((results) {
    final spoken = syncAllSpoken(l10n, results);
    if (spoken != null) SemanticsService.sendAnnouncement(view, spoken, direction);
  });
}

/// 「更新全部」结束后说的那一句：全部成功一句，有失败时说有几个失败。一个订阅都没有时不说。
String? syncAllSpoken(S l10n, List<bool> results) {
  if (results.isEmpty) return null;
  final failed = results.where((ok) => !ok).length;
  return failed == 0 ? l10n.a11ySyncAllDone : l10n.a11ySyncAllFailed(failed);
}

/// 订阅右上角「…」里的操作：更新、编辑、订阅主页（有的话）、删除。
Future<void> showSubscriptionMenu(BuildContext context, int profileId) {
  final itemCubit = context.read<SubscriptionItemCubit>();
  final profile = itemCubit.state.items[profileId]?.profile;
  if (profile == null) return Future.value();
  // 鼠标操作的平台：菜单在这一条的右下方弹出，不从窗口底部升起面板
  if (isDesktopPlatform) {
    return showMenuBelow(context, alignEnd: true, subscriptionMenuItems(context, profileId));
  }
  return _showSubscriptionSheet(context, profileId, profile);
}

/// 「打开订阅主页（example.com）」。取不出主机名时不带括号。
String _openSiteLabel(S l10n, String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? l10n.a11yOpenSubscriptionSite : '${l10n.a11yOpenSubscriptionSite}（$host）';
}

/// 鼠标操作的平台上一个订阅的菜单项（「…」和右键用同一份）：更新、编辑、复制链接、订阅主页
/// （有的话）、删除。
List<ContextMenuItem> subscriptionMenuItems(BuildContext context, int profileId) {
  final itemCubit = context.read<SubscriptionItemCubit>();
  final profile = itemCubit.state.items[profileId]?.profile;
  if (profile == null) return const [];
  final l10n = S.of(context);
  return [
      ContextMenuItem(
        label: l10n.syncSubscription,
        onSelected: () {
          if (!context.mounted) return;
          // 这一条正在更新时登不登记结束时的播报，由 syncFromSubscriptionsPage 按在途的那一次判断
          syncFromSubscriptionsPage(context, itemCubit, profileId, l10n);
        },
      ),
      ContextMenuItem(
        label: l10n.editSubscription,
        onSelected: () {
          if (!context.mounted) return;
          context.push(AppRouter.editSub.replaceFirst(':id', profileId.toString()), extra: AppRouter.fromSubscriptionsPage);
        },
      ),
      if (!isLocalFileSubscription(profile.url))
        ContextMenuItem(
          label: l10n.copyLink,
          onSelected: () {
            if (context.mounted) copyText(context, profile.url);
          },
        ),
      if (profile.webPageUrl != null)
        // 写上是哪个网站：只写「打开订阅主页」，人不知道会打开什么
        ContextMenuItem(
          label: _openSiteLabel(l10n, profile.webPageUrl!),
          onSelected: () => launchUrl(Uri.parse(profile.webPageUrl!)),
        ),
      ContextMenuItem(
        label: l10n.deleteSubscription,
        onSelected: () {
          if (!context.mounted) return;
          showConfirmSheet(
            context,
            title: l10n.confirmDelete,
            message: l10n.confirmDeleteMsg(profile.name),
            confirmLabel: l10n.delete,
            destructive: true,
          ).then((ok) {
            if (ok && context.mounted) context.read<SubsCubit>().delete(profileId);
          });
        },
      ),
  ];
}

Future<void> _showSubscriptionSheet(BuildContext context, int profileId, ProfileEntry profile) {
  final itemCubit = context.read<SubscriptionItemCubit>();
  // 面板里的动作用这一页所在的导航器的 context，不用列表项自己的：面板开着时转屏、改分屏大小，
  // 订阅页会换一种滚动组件，列表项卸载重建，它的 context 就不能用了；导航器随主框架搬移，一直在
  final host = Navigator.of(context).context;
  return showModalBottomSheet<void>(
    context: context,
    // 从整屏弹出，不被悬浮底部栏盖住
    useRootNavigator: true,
    // 矮屏（手机横屏）放不下四行时可以滚动，最下面的「删除」不被裁掉
    isScrollControlled: true,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      final l10n = S.of(sheetContext);
      Widget row(BorderRadius radius, IconData icon, String text, VoidCallback onTap, {Color? color, String? sub, Key? key, String? semanticLabel}) {
        return Tile(
          key: key,
          radius: radius,
          semanticLabel: semanticLabel,
          onTap: onTap,
          child: Row(
            children: [
              Icon(icon, size: 20, color: color ?? tone.mut),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color ?? tone.ink)),
                    if (sub != null)
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: tone.mut)),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Semantics(
                  header: true,
                  child: Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                  ),
                ),
              ),
              TileColumn(
                children: [
                  (r) => row(r, CsIcons.sync, l10n.syncSubscription, () {
                    Navigator.pop(sheetContext);
                    if (host.mounted) syncFromSubscriptionsPage(host, itemCubit, profileId, l10n);
                  }),
                  (r) => row(r, CsIcons.edit, l10n.editSubscription, () {
                    Navigator.pop(sheetContext);
                    if (!host.mounted) return;
                    host.push(
                      AppRouter.editSub.replaceFirst(':id', profileId.toString()),
                      extra: AppRouter.fromSubscriptionsPage,
                    );
                  }),
                  // 订阅主页链接（响应头 profile-web-page-url，随抓取更新列）：有值才显示
                  if (profile.webPageUrl != null)
                    (r) => row(
                      r,
                      CsIcons.openInNew,
                      // 主行写这一行是做什么的，网址放副行（只写一个裸网址，人不知道点了会怎样）
                      l10n.a11yOpenSubscriptionSite,
                      () {
                        Navigator.pop(sheetContext);
                        launchUrl(Uri.parse(profile.webPageUrl!));
                      },
                      key: const ValueKey('profile_web_page_url'),
                      sub: profile.webPageUrl,
                      semanticLabel: '${l10n.a11yOpenSubscriptionSite}${l10n.a11ySeparator}${profile.webPageUrl}',
                    ),
                  (r) => row(r, CsIcons.delete, l10n.deleteSubscription, () {
                    Navigator.pop(sheetContext);
                    if (!host.mounted) return;
                    showConfirmSheet(
                      host,
                      title: l10n.confirmDelete,
                      message: l10n.confirmDeleteMsg(profile.name),
                      confirmLabel: l10n.delete,
                      destructive: true,
                    ).then((ok) {
                      if (ok && host.mounted) host.read<SubsCubit>().delete(profileId);
                    });
                  }, color: tone.bad),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 导入时跳过的节点那一行：「跳过 N 个不能用的节点」和「查看」。
///
/// 不是失败（其余节点照常能用），所以是次要色，没有红字。跳过的节点清空以后这一行收起；
/// 收起的那一小段时间里仍写上一次的个数，不变成「跳过 0 个」。
class _SkippedLine extends StatefulWidget {
  const _SkippedLine({
    required this.skipped,
    required this.ink,
    required this.mut,
    required this.capsuleColor,
    required this.profileName,
  });

  final List<SkippedOutbound> skipped;
  final Color ink;
  final Color mut;
  final Color capsuleColor;
  final String profileName;

  @override
  State<_SkippedLine> createState() => _SkippedLineState();
}

class _SkippedLineState extends State<_SkippedLine> {
  late List<SkippedOutbound> _shown = widget.skipped;

  @override
  void didUpdateWidget(_SkippedLine old) {
    super.didUpdateWidget(old);
    if (widget.skipped.isNotEmpty) _shown = widget.skipped;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    return Unfold(
      open: widget.skipped.isNotEmpty,
      child: Row(
        key: const ValueKey('subscription_skipped'),
        children: [
          ExcludeSemantics(child: Icon(CsIcons.filterList, size: 14, color: widget.mut)),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              l10n.skippedNodesRow(_shown.length),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: widget.mut),
            ),
          ),
          const SizedBox(width: 8),
          // 和失败行的动作同一种胶囊：看得见的高 32，可点 48
          Capsule(
            key: const ValueKey('subscription_skipped_action'),
            bodyKey: const ValueKey('subscription_skipped_capsule'),
            size: CapsuleSize.action,
            grow: false,
            color: widget.capsuleColor,
            semanticLabel: '${l10n.skippedNodesView}${l10n.a11ySeparator}${l10n.skippedNodesTitle}${l10n.a11ySeparator}${widget.profileName}',
            onTap: () => showSkippedNodes(context, _shown),
            child: CapsuleLabel(l10n.skippedNodesView, size: CapsuleSize.action, maxScale: 1.3, color: widget.ink),
          ),
        ],
      ),
    );
  }
}

/// 列出导入时跳过的节点：节点名，和导入检查给的原文（类型和原因，不翻译）。
///
/// 只是看的清单，不能点，所以每一项没有底色。触控的平台从底部升起，鼠标操作的平台是窗口中间的
/// 小面板（见 [showPanelSheet]）。
Future<void> showSkippedNodes(BuildContext context, List<SkippedOutbound> skipped) {
  final l10n = S.of(context);
  return showPanelSheet<void>(
    context,
    label: l10n.skippedNodesTitle,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      // 加在这里的内容外面的高度：底部面板上面的拖动把手占 kMinInteractiveDimension 高；
      // 鼠标操作的平台上 showPanelSheet 在内容上面补 16 的边距
      final outside = isDesktopPlatform
          ? 16.0
          : (Theme.of(sheetContext).bottomSheetTheme.showDragHandle ?? false)
          ? kMinInteractiveDimension
          : 0.0;
      return ConstrainedBox(
        // 节点很多时面板不盖满整屏，在里面滚动：上限按整块面板算，把手（或上边距）和底部安全区都在 0.75 以内。
        // 标题和说明跟清单一起滚：只滚清单时，矮的屏上字号调大，固定的那一截能把清单挤得没有高度
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(sheetContext).height * 0.75 - outside).clamp(0.0, double.infinity),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.skippedNodesTitle,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(l10n.skippedNodesNote, style: TextStyle(fontSize: 13, height: 1.5, color: tone.mut)),
                  const SizedBox(height: 12),
                  for (final node in skipped)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 显示出来是空的名字（只有不画的旗、只有空白）：不留一行空白的标题
                          if (displayNodeName(node.tag).trim().isNotEmpty) ...[
                            Text(
                              displayNodeName(node.tag),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone.ink),
                            ),
                            const SizedBox(height: 2),
                          ],
                          Text(
                            // 原因里可能带着别的节点名（例如被跳过的前置节点），同样按界面上节点名的样子写
                            '${node.type} · ${displayNodeName(node.reason)}',
                            style: TextStyle(fontSize: 12, height: 1.4, color: tone.mut),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

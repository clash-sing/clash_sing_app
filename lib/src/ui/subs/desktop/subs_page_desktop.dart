
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:clash_sing_app/src/ui/subs/mobile/subs_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的订阅页：一张表，名称、剩余流量、到期、上次更新各一列，几个订阅可以直接比。
class SubsPageDesktop extends StatefulWidget {
  const SubsPageDesktop({super.key});

  @override
  State<SubsPageDesktop> createState() => _SubsPageDesktopState();
}

class _SubsPageDesktopState extends State<SubsPageDesktop> {
  /// 每一行的焦点，按订阅的编号。
  final Map<int, FocusNode> _nodes = {};

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeOf(int id) => _nodes.putIfAbsent(id, FocusNode.new);

  /// 删掉 [id]。键盘焦点在这一行上时，删完给同一个位置的那一行，后面没有了就给上一行。
  /// 用鼠标点的行没有焦点，不动。
  Future<void> _delete(int id) async {
    final subs = context.read<SubsCubit>();
    final ids = subs.state.profileIds;
    final node = _nodeOf(id);
    // 确认的那一层刚关，焦点还没回来：看这一页记着的是哪一行
    final focused = node.enclosingScope?.focusedChild == node;
    final at = ids.indexOf(id);
    final next = ids.elementAtOrNull(at + 1) ?? (at > 0 ? ids[at - 1] : null);
    await subs.delete(id);
    if (mounted && focused && next != null) _nodeOf(next).requestFocus();
  }

  /// 内容到窗口边（或侧栏）的距离。
  static const double _edge = DesktopLook.blockEdge;

  @override
  Widget build(BuildContext context) {
    final ids = context.watch<SubsCubit>().state.profileIds;
    final currentId = context.select<ProfileCubit, int>((c) => c.state.profileId);
    final l10n = S.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth - _edge * 2;
            final columns = SubscriptionColumns.of(context, width);
            const inset = EdgeInsets.symmetric(horizontal: _edge);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  // 标题和表头之间：和规则页的层间距一样
                  padding: const EdgeInsets.fromLTRB(
                    _edge - PageTitle.edgeInset,
                    12,
                    _edge - PageTitle.edgeInset,
                    DesktopLook.layerGap,
                  ),
                  child: PageTitle(
                    title: l10n.subscriptions,
                    // 一个订阅都没有时，添加的入口只留下面那一块
                    actions: ids.isEmpty
                        ? const []
                        : _actions(context, l10n, labelled: width / scaledExtent(context, 1) >= 400),
                  ),
                ),
                if (ids.isEmpty)
                  Expanded(
                    child: EmptyAction(
                      title: l10n.noSubscriptionsYet,
                      tip: l10n.firstRunHint,
                      actionKey: const ValueKey('subs-add-subscription'),
                      actionLabel: l10n.addSubscription,
                      onAction: () => context.push(AppRouter.editSub),
                      shortcut: l10n.shortcutHint(
                        desktopShortcutLabel(
                          DesktopCommand.addSubscription,
                          macOS: defaultTargetPlatform == TargetPlatform.macOS,
                        ),
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: inset,
                    child: SubscriptionTableHeader(columns: columns),
                  ),
                  Expanded(
                    // 换当前订阅时选中的底色从旧的一行滑到新的一行
                    child: SelectionSlide(
                      selectedId: currentId,
                      child: BottomFade.onMac(
                        child: ListView.separated(
                          key: const PageStorageKey('subs-list'),
                          padding: inset.add(const EdgeInsets.only(bottom: 16)),
                          itemCount: ids.length,
                          separatorBuilder: (_, _) => SizedBox(height: PointerDensity.gap),
                          itemBuilder: (context, i) => SubscriptionTableRow(
                            key: ValueKey('subscription-row-${ids[i]}'),
                            profileId: ids[i],
                            columns: columns,
                            focusNode: _nodeOf(ids[i]),
                            onDelete: () => _delete(ids[i]),
                            onTap: (name) => requestSwitchSubscription(
                              context,
                              id: ids[i],
                              currentId: currentId,
                              name: name,
                              proxyState: context.read<VpnBloc>().state.proxyState,
                              select: context.read<SubsCubit>().select,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// 「更新全部」和「添加订阅」。窄得放不下字时是两颗圆形的图标按钮。
  List<Widget> _actions(BuildContext context, S l10n, {required bool labelled}) {
    final tone = AppTone.of(context);
    void updateAll() => syncAllFromSubscriptionsPage(context, context.read<SubsCubit>(), l10n);
    void add() => context.push(AppRouter.editSub);
    if (!labelled) {
      return [
        SyncAllButton(tooltip: l10n.syncAllSubscriptions, onTap: updateAll),
        RoundIconButton(
          key: const ValueKey('subs-add'),
          icon: CsIcons.add,
          tooltip: l10n.addSubscription,
          primary: true,
          onTap: add,
        ),
      ];
    }
    Widget action(
      Widget icon,
      String label, {
      Key? key,
      String? spoken,
      required Color fill,
      required Color ink,
      required VoidCallback onTap,
    }) => Capsule(
      key: key,
      size: CapsuleSize.header,
      color: fill,
      ghost: false,
      // 图标自己带着一点留白：左边少留一些，看起来两边一样
      padding: const EdgeInsetsDirectional.only(start: 11, end: 14),
      semanticLabel: spoken,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 5),
          CapsuleLabel(label, size: CapsuleSize.header, color: ink),
        ],
      ),
    );
    return [
      SyncAllButton(
        tooltip: l10n.syncAllSubscriptions,
        onTap: updateAll,
        iconSize: 18,
        builder: (context, icon, onTap) => action(
          icon,
          l10n.updateAll,
          spoken: l10n.syncAllSubscriptions,
          fill: DesktopLook.fill(tone),
          ink: tone.ink,
          onTap: onTap,
        ),
      ),
      action(
        Icon(CsIcons.add, size: 18, color: tone.onSel),
        l10n.addSubscription,
        key: const ValueKey('subs-add'),
        fill: tone.sel,
        ink: tone.onSel,
        onTap: add,
      ),
    ];
  }
}

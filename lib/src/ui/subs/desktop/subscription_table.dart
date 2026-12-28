import 'dart:async';

import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 没有这一项数据。
const String _none = '—';

/// 行的左右内边距。右边窄一些：行尾的键自己带着 28 的底。
const double _padStart = 10;
const double _padEnd = 6;

/// 两列之间。
const double _columnGap = 12;

/// 字标和名字之间。
const double _markGap = 12;

/// 行尾一颗键的大小。
const double _keySize = 28;

/// 「上次更新」的短写法：今天的写「今天 08:05」，今年的写到月日和时刻，更早的只写日期。
String updatedShort(S l10n, DateTime? at, {DateTime? now}) {
  if (at == null) return _none;
  final today = now ?? DateTime.now();
  if (at.year != today.year) return at.formatDateTime(format: DateUtil.yyyyMMdd);
  if (at.month != today.month || at.day != today.day) return at.formatDateTime(format: 'MM-dd HH:mm');
  return l10n.todayAt(at.formatDateTime(format: 'HH:mm'));
}

/// 这一行的订阅（库里的那一行）。条目还没有时是 null。
///
/// 配置文件读不出来（例如重装时被删了、库还在）时条目里没有订阅行，手机、主页、电视据此不显示它；
/// 表格里仍要有这一行，好让人更新或删除它：名字这些从库里取。
ProfileEntry? _profileOf(SubscriptionItemEntry? entry, int profileId) =>
    entry == null ? null : entry.profile ?? sl<ProfileRepository>().getProfile(profileId);

/// 表格的列宽：名称占剩下的，其余固定。表头和每一行用同一份。
///
/// 窄的时候先收掉「上次更新」（写到名字下面）和行尾的两颗键（都在「…」的菜单里）；
/// 再窄就不分列，流量和到期换到名字下面一行，也没有表头。
class SubscriptionColumns {
  const SubscriptionColumns({
    required this.traffic,
    required this.expiry,
    this.updated,
    required this.keys,
    this.mark = false,
  });

  /// [width] 是表格多宽。字号放大时列跟着放宽。
  factory SubscriptionColumns.of(BuildContext context, double width) {
    final scale = scaledExtent(context, 1);
    const allKeys = _keySize * 3 + 4;
    final (double? traffic, double expiry, double? updated, double keys) = switch (width / scale) {
      >= 800 && final w => (
        190 + DesktopLook.extraColumn(w, 0.16),
        150 + DesktopLook.extraColumn(w, 0.13),
        130 + DesktopLook.extraColumn(w, 0.11),
        allKeys,
      ),
      // 再窄就收掉一列：字标和名字合起来至少要有 140
      >= 600 => (132, 88, 88, allKeys),
      >= 380 => (124, 84, null, _keySize),
      _ => (null, 84, null, _keySize),
    };
    return SubscriptionColumns(
      traffic: traffic == null ? null : traffic * scale,
      expiry: expiry * scale,
      updated: updated == null ? null : updated * scale,
      keys: keys,
      // 第一次打开的窗口里就有（Windows 上按字号折算是 527）。再窄的话名字那一列只剩一百多，留给名字
      mark: width / scale >= 460,
    );
  }

  /// null 是不分列。
  final double? traffic;
  final double expiry;

  /// null 是没有「上次更新」这一列。
  final double? updated;
  final double keys;

  /// 名字前面画不画字标（[SubscriptionMark]）。
  final bool mark;

  bool get stacked => traffic == null;

  /// 行尾放得下更新、编辑、更多三颗，否则只有「…」。
  bool get allKeys => keys > _keySize;

  Widget layout({required Widget name, required Widget traffic, required Widget expiry, Widget? updated, Widget? end}) {
    if (this.traffic case final width?) {
      Widget cell(double width, Widget child) => SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: _columnGap),
          child: Align(alignment: AlignmentDirectional.centerStart, child: child),
        ),
      );
      return Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: _columnGap),
              child: name,
            ),
          ),
          cell(width, traffic),
          cell(this.expiry, expiry),
          if (this.updated case final width?) cell(width, updated ?? const SizedBox()),
          SizedBox(width: keys, child: end),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: name),
            const SizedBox(width: 8),
            SizedBox(width: keys, child: end),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 24, runSpacing: 6, children: [traffic, expiry]),
      ],
    );
  }
}

/// 表头。每一行读的已经是完整的一句：表头只给看的人。
class SubscriptionTableHeader extends StatelessWidget {
  const SubscriptionTableHeader({super.key, required this.columns});

  final SubscriptionColumns columns;

  @override
  Widget build(BuildContext context) {
    if (columns.stacked) return const SizedBox(height: 4);
    final l10n = S.of(context);
    final style = TextStyle(fontSize: AppType.s11, fontWeight: FontWeight.w400, color: AppTone.of(context).mut);
    Widget text(String label) => Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    return ExcludeSemantics(
      child: Container(
        height: deskExtent(context, 33),
        padding: const EdgeInsetsDirectional.only(start: _padStart, end: _padEnd),
        child: columns.layout(
          // 有字标时对着名字，不对着字标
          name: Padding(
            padding: EdgeInsetsDirectional.only(start: columns.mark ? SubscriptionMark.size + _markGap : 0),
            child: text(l10n.columnName),
          ),
          traffic: text(l10n.columnTrafficLeft),
          expiry: text(l10n.columnExpiry),
          updated: text(l10n.columnUpdated),
        ),
      ),
    );
  }
}

/// 一个订阅：名称、剩余流量、到期、上次更新。点一下换成当前订阅；鼠标停着时行尾出更新、编辑、更多。
///
/// 键盘一行只停一次：更新、编辑这些从右键菜单（菜单键或 Shift+F10）里选。
class SubscriptionTableRow extends StatefulWidget {
  const SubscriptionTableRow({
    super.key,
    required this.profileId,
    required this.columns,
    this.focusNode,
    required this.onTap,
    required this.onDelete,
  });

  final int profileId;
  final SubscriptionColumns columns;

  /// 现在几点。测试里换掉。
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// 点了这一行，给的是订阅名。
  final ValueChanged<String> onTap;

  /// 这一行的键盘焦点。
  final FocusNode? focusNode;

  /// 在菜单里选了删除，也确认过了。
  final VoidCallback onDelete;

  @override
  State<SubscriptionTableRow> createState() => _SubscriptionTableRowState();
}

class _SubscriptionTableRowState extends State<SubscriptionTableRow> {
  /// 「今天」「还剩几天」是按画的那一刻算的，应用常驻时过了零点要重画。每分钟看一次日期：
  /// 定时到零点的话，电脑睡过零点再醒来会晚很久。
  late final Timer _dayCheck;
  int _day = SubscriptionTableRow.clock().day;

  @override
  void initState() {
    super.initState();
    _dayCheck = Timer.periodic(const Duration(minutes: 1), (_) {
      final day = SubscriptionTableRow.clock().day;
      if (day != _day) setState(() => _day = day);
    });
  }

  @override
  void dispose() {
    _dayCheck.cancel();
    super.dispose();
  }

  /// 这一行的菜单开着：鼠标已经在菜单上了，这一行仍是停着的样子。
  bool _menuOpen = false;

  void _setMenuOpen(bool open) {
    if (mounted) setState(() => _menuOpen = open);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.profileId;
    final current = context.select<ProfileCubit, bool>((c) => c.state.profileId == id);
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>((c) => c.state.items[id]);
    final profile = entry == null || entry.isLoading ? null : _profileOf(entry, id);
    if (entry == null || profile == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.read<SubscriptionItemCubit>().ensureLoaded(id);
      });
      return const SizedBox.shrink();
    }
    // 条目里没有读出来的配置：更新以后才能用。更新失败、编辑改名后条目会带上库里的行，配置仍然没有
    final missing = entry.singBox == null;
    final shown = entry.copyWith(profile: profile);
    final menu = subscriptionMenuItems(context, id, onDelete: widget.onDelete);
    return ContextMenuRegion(
      items: menu,
      onOpenChanged: _setMenuOpen,
      // 鼠标在不在上面记在外面：换当前订阅时新旧两种样子各画一份，两份要一样
      child: HoverBuilder(
        builder: (context, hovered) => SelectionReveal(
          id: id,
          selected: current,
          builder: (context, selected) => _body(
            context,
            shown,
            // 换当前订阅时两种样子各画一份：焦点只挂在能点的那一份上。两份都挂的话，
            // 滑完撤掉一份时焦点跟着丢，这一行也不再接焦点
            focusNode: selected == current ? widget.focusNode : null,
            current: selected,
            active: hovered || _menuOpen,
            menu: menu,
            missing: missing,
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    SubscriptionItemEntry entry, {
    required FocusNode? focusNode,
    required bool current,
    required bool active,
    required List<ContextMenuItem> menu,
    required bool missing,
  }) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final profile = entry.profile!;
    final columns = widget.columns;
    final summary = summarizeSubscription(
      usedBytes: entry.usedData,
      totalBytes: entry.totalData,
      expireAt: expiryDate(profile.expireAt),
      now: SubscriptionTableRow.clock(),
    );
    final busy = entry.syncStatus == SyncStatus.loading;
    // 配置文件读不出来（[missing]）：名字下面写「更新后可用」，读不出来本身不算更新失败，更新失败了照常写原因
    // 失败以后正在重试的这段时间里，失败的那一行不收起
    final failed =
        (entry.syncStatus == SyncStatus.error && (!missing || entry.failure != null)) ||
        (busy && entry.failure != null);
    // 这一行下面有一小行（失败的原因、跳过的节点）
    final noted = failed || entry.skipped.isNotEmpty;
    final count = '${profile.outboundsCount ?? '--'}';
    final updated = updatedShort(l10n, profile.lastUpdated, now: SubscriptionTableRow.clock());
    final small = TextStyle(fontSize: AppType.s11, color: tone.mut);
    final name = Semantics(
      // 整行读成一句话，挂在名字这一段上；其余几格不再各读一遍
      label: subscriptionSpoken(
        l10n,
        name: profile.name,
        current: current,
        sync: missing && !busy && !failed ? null : entry.syncStatus,
        failure: entry.failure,
        failureNodes: entry.failureNodes,
        summary: summary,
        tail: missing
            ? l10n.configFileMissing
            : l10n
                  .proxiesAndUpdated(count, profile.lastUpdated?.formatToMinute() ?? '--')
                  .replaceAll(' · ', l10n.a11ySeparator),
      ),
      child: ExcludeSemantics(
        child: _marked(profile, Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: FullTextTip(
                    message: profile.name,
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppType.s13,
                        fontWeight: current ? FontWeight.w800 : FontWeight.w400,
                        color: current ? tone.sel : tone.ink,
                      ),
                    ),
                  ),
                ),
                if (current) ...[const SizedBox(width: 8), _CurrentBadge(tone: tone, label: l10n.activeTag)],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              missing
                  ? l10n.configFileMissing
                  : columns.updated != null || profile.lastUpdated == null
                  ? l10n.nodeTotal(count)
                  : l10n.nodeTotalAndUpdated(count, updated),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: small,
            ),
          ],
        )),
      ),
    );
    return Pressable(
      scale: 1,
      hoverDim: false,
      focusNode: focusNode,
      focusRadius: PointerDensity.rowRadius,
      focusColor: tone.sel,
      selected: current,
      customSemanticsActions: contextMenuSemanticsActions(menu),
      // 没有配置文件的订阅换成当前的也连不上：点它先更新，更新好了再点才是换成当前订阅
      onTap: missing
          ? () => syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), widget.profileId, l10n)
          : () => widget.onTap(profile.name),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: PointerDensity.rowRadius,
          color: current
              ? DesktopLook.selectedFill(tone)
              : active
              ? DesktopLook.hover(tone)
              : DesktopLook.hover(tone).withValues(alpha: 0),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: _padStart, end: _padEnd),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                // 下面跟着失败、跳过节点那一小行时：这一行的下边距挪到那一小行的下面，
                // 它贴着自己这一行、和下一行隔开，看得出是哪个订阅的。行里的内容不动
                constraints: BoxConstraints(minHeight: deskExtent(context, 59) - (noted ? 8 : 0)),
                padding: EdgeInsets.only(top: 8, bottom: noted ? 0 : 8),
                alignment: AlignmentDirectional.centerStart,
                child: columns.layout(
                  name: name,
                  traffic: ExcludeSemantics(child: _Traffic(summary: summary)),
                  expiry: ExcludeSemantics(child: _Expiry(summary: summary)),
                  updated: ExcludeSemantics(
                    child: Tooltip(
                      message: profile.lastUpdated?.formatToMinute() ?? '',
                      excludeFromSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          updated,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: AppType.s12,
                            color: tone.mut,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                  end: busy ? _Busy(color: tone.ink) : (active ? _keys(context, l10n, current: current) : null),
                ),
              ),
              // 失败的原因、跳过的节点写在这一行自己里面，图标和订阅名在同一条竖线上
              Padding(
                padding: EdgeInsetsDirectional.only(start: columns.mark ? SubscriptionMark.size + _markGap : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Unfold(
                      open: failed,
                      child: SubscriptionFailureLine(profileId: widget.profileId, entry: entry, ink: tone.ink, highlighted: current),
                    ),
                    SubscriptionSkippedLine(
                      skipped: entry.skipped,
                      ink: tone.ink,
                      mut: tone.mut,
                      capsuleColor: current ? tone.ink.withValues(alpha: 0.08) : DesktopLook.fill(tone),
                      profileName: profile.name,
                    ),
                  ],
                ),
              ),
              if (noted) const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// 名字前面加上字标；放不下时只有名字。
  Widget _marked(ProfileEntry profile, Widget name) => widget.columns.mark
      ? Row(
          children: [
            SubscriptionMark(id: profile.id, name: profile.name),
            const SizedBox(width: _markGap),
            Expanded(child: name),
          ],
        )
      : name;

  /// 行尾的键。读屏用这一行的自定义操作，键盘用右键菜单：这里只给鼠标。
  Widget _keys(BuildContext context, S l10n, {required bool current}) => ExcludeSemantics(
    child: ExcludeFocus(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 2,
        children: [
          if (widget.columns.allKeys) ...[
            _RowKey(
              key: const ValueKey('subscription_sync'),
              icon: CsIcons.sync,
              tip: l10n.syncSubscription,
              onSelected: current,
              onTap: (_) =>
                  syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), widget.profileId, l10n),
            ),
            _RowKey(
              key: const ValueKey('subscription_edit'),
              icon: CsIcons.edit,
              tip: l10n.editSubscription,
              onSelected: current,
              onTap: (_) => _editSubscription(context, widget.profileId),
            ),
          ],
          _RowKey(
            key: const ValueKey('subscription_more'),
            icon: CsIcons.moreHoriz,
            tip: l10n.moreActions,
            onSelected: current,
            onTap: (anchor) async {
              _setMenuOpen(true);
              await showMenuBelow(anchor, alignEnd: true, subscriptionMenuItems(this.context, widget.profileId, onDelete: widget.onDelete));
              _setMenuOpen(false);
            },
          ),
        ],
      ),
    ),
  );
}

/// 订阅名前面的字标：一小块颜色，上面是名字里的第一个字。四种颜色轮着用，排在一起的几个订阅好分辨。
///
/// 颜色只用来分辨，不表示状态：不用品牌蓝（它只说连着），也不用红、琥珀、绿。
/// 按订阅的编号取，改名、换顺序、换当前订阅都不变。
class SubscriptionMark extends StatelessWidget {
  const SubscriptionMark({super.key, required this.id, required this.name});

  final int id;
  final String name;

  static const double size = 32;

  static const _colors = [Color(0xFF4F6886), Color(0xFF0B7A85), Color(0xFFB83D75), Color(0xFF9A5B3C)];
  static final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static Color colorOf(int id) => _colors[(id - 1) % _colors.length];

  @override
  Widget build(BuildContext context) {
    // 机场的名字常以括号、星号、火箭这类符号开头：取第一个字母、数字或汉字
    final letter = _letter.stringMatch(name)?.toUpperCase();
    const white = Color(0xFFFFFFFF);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colorOf(id), borderRadius: const BorderRadius.all(Radius.circular(9))),
      child: letter == null
          ? const Icon(CsIcons.bookmark, size: 16, color: white)
          : CjkLift(
              text: letter,
              fontSize: 15,
              child: Text(
                letter,
                // 是一个标志，不跟着系统字号变大
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w700, color: white),
              ),
            ),
    );
  }
}

/// 「当前」。
class _CurrentBadge extends StatelessWidget {
  const _CurrentBadge({required this.tone, required this.label});

  final AppTone tone;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: ShapeDecoration(shape: const StadiumBorder(), color: tone.sel),
    child: Text(
      label,
      style: TextStyle(fontSize: AppType.s10, fontWeight: FontWeight.w700, color: tone.onSel),
    ),
  );
}

/// 正在更新：占着行尾最右边那颗键的位置。
class _Busy extends StatelessWidget {
  const _Busy({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox.square(
        dimension: _keySize,
        child: Center(
          child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color)),
        ),
      ),
    ),
  );
}

/// 行尾的一颗键：平时只有图标，鼠标停着时才有底。
class _RowKey extends StatelessWidget {
  const _RowKey({super.key, required this.icon, required this.tip, required this.onSelected, required this.onTap});

  final IconData icon;
  final String tip;

  /// 在当前订阅那一行上：那一行自己有底色，键的底要再深一点才看得出。
  final bool onSelected;
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Tooltip(
      message: tip,
      excludeFromSemantics: true,
      child: HoverBuilder(
        builder: (context, hovered) => Pressable(
          scale: 0.94,
          hoverDim: false,
          focusRadius: PointerDensity.rowRadius,
          onTap: () => onTap(context),
          child: Container(
            width: _keySize,
            height: _keySize,
            decoration: BoxDecoration(
              borderRadius: PointerDensity.rowRadius,
              color: tone.ink.withValues(alpha: !hovered ? 0 : (onSelected ? 0.10 : 0.08)),
            ),
            child: Icon(icon, size: 17, color: tone.ink),
          ),
        ),
      ),
    );
  }
}

TextStyle _number(Color color) => TextStyle(
  fontSize: AppType.s13,
  fontWeight: FontWeight.w700,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// 没有这一项：订阅没有提供。
class _NoInfo extends StatelessWidget {
  const _NoInfo();

  @override
  Widget build(BuildContext context) => Tooltip(
    message: S.of(context).noUsageInfo,
    excludeFromSemantics: true,
    child: Text(
      _none,
      style: TextStyle(fontSize: AppType.s13, color: AppTone.of(context).mut),
    ),
  );
}

/// 剩余流量：「163 GB / 200 GB」和按剩余比例画的一条。
///
/// 数字和旁边的名称、天数在一条线上：条的下面空 [_under]，这一块和名称那一块一样高。
class _Traffic extends StatelessWidget {
  const _Traffic({required this.summary});

  final SubscriptionSummary? summary;

  static const double _under = 5;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final summary = this.summary;
    if (summary == null) return const _NoInfo();
    final share = summary.remainingShare;
    if (share == null) return Text(S.of(context).unlimitedData, maxLines: 1, style: _number(tone.ink));
    final left = summary.traffic == TrafficKind.exhausted ? '0 GB' : '${summary.trafficNumber} ${summary.trafficUnit}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 数字很长时整个缩小，不截断
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: left, style: _number(summary.trafficAlarm ? tone.bad : tone.ink)),
                TextSpan(
                  text: ' / ${summary.totalText}',
                  style: TextStyle(
                    fontSize: AppType.s12,
                    color: tone.mut,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            maxLines: 1,
          ),
        ),
        const SizedBox(height: 6 + _under),
        Container(
          key: const ValueKey('traffic-bar'),
          width: scaledExtent(context, 112),
          height: 4,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(shape: const StadiumBorder(), color: tone.ink.withValues(alpha: 0.13)),
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            key: const ValueKey('traffic-left'),
            widthFactor: share,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: summary.trafficAlarm ? tone.bad : tone.sel,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        const SizedBox(height: _under),
      ],
    );
  }
}

/// 到期：还有几天，下面是日期。
class _Expiry extends StatelessWidget {
  const _Expiry({required this.summary});

  final SubscriptionSummary? summary;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final summary = this.summary;
    if (summary == null) return const _NoInfo();
    final text = switch (summary.expiry) {
      ExpiryKind.days => '${summary.days} ${l10n.daysUnit(summary.days)}',
      ExpiryKind.today => l10n.todayWord,
      ExpiryKind.expired => l10n.expiredWord,
      ExpiryKind.never => l10n.neverExpires,
    };
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, maxLines: 1, style: _number(summary.expiryAlarm ? tone.bad : tone.ink)),
          if (summary.expireAt case final at?) ...[
            const SizedBox(height: 2),
            Text(
              at.formatDateTime(format: DateUtil.yyyyMMdd),
              maxLines: 1,
              style: TextStyle(
                fontSize: AppType.s11,
                color: tone.mut,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

void _editSubscription(BuildContext context, int profileId) =>
    // 说明是从订阅页进去的：保存后那一次更新失败时不弹提示条（行里有失败的那一行）
    context.push(AppRouter.editSub.replaceFirst(':id', '$profileId'), extra: AppRouter.fromSubscriptionsPage);

/// 「打开订阅主页（example.com）」。取不出主机名时不带括号。
String _openSiteLabel(S l10n, String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? l10n.a11yOpenSubscriptionSite : l10n.openSubscriptionSiteAt(host);
}

/// 一个订阅的菜单项（「…」和右键用同一份）：更新、编辑、复制链接、订阅主页（有的话）、删除。
List<ContextMenuItem> subscriptionMenuItems(BuildContext context, int profileId, {required VoidCallback onDelete}) {
  final itemCubit = context.read<SubscriptionItemCubit>();
  final profile = _profileOf(itemCubit.state.items[profileId], profileId);
  if (profile == null) return const [];
  final l10n = S.of(context);
  return [
    ContextMenuItem(
      label: l10n.syncSubscription,
      onSelected: () {
        // 这一条正在更新时登不登记结束时的播报，由 syncFromSubscriptionsPage 按在途的那一次判断
        if (context.mounted) syncFromSubscriptionsPage(context, itemCubit, profileId, l10n);
      },
    ),
    ContextMenuItem(
      label: l10n.editSubscription,
      onSelected: () {
        if (context.mounted) _editSubscription(context, profileId);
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
      divider: true,
      destructive: true,
      onSelected: () {
        if (!context.mounted) return;
        showConfirmSheet(
          context,
          title: l10n.deleteNamedTitle(shortName(profile.name)),
          message: l10n.cannotUndo,
          confirmLabel: l10n.delete,
          destructive: true,
        ).then((ok) {
          if (ok && context.mounted) onDelete();
        });
      },
    ),
  ];
}

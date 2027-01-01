import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/mobile/new_day.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart' show profileOfItem;
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_list_edge.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/date_util.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 订阅页：卡片列表（当前订阅是深蓝的整块，和手机一样）+ 末尾的「添加订阅」（打开「用手机添加订阅」页）。
///
/// 从主屏的订阅行打开，按返回键回主屏。打开时焦点落在当前订阅上。确认键直接做事、不弹菜单：
/// 别的订阅上是「设为当前」（留在这一页），当前订阅上是「更新」。每张卡片最右边竖排
/// 「更新」「删除」两颗胶囊：从卡片按 → 到「更新」，按 ← 回卡片；上下键在卡片之间走，
/// 在胶囊上时在胶囊这一列里走。还没有订阅时只有末尾的「添加订阅」一行，焦点落在它上面。
class SubsPageTv extends StatefulWidget {
  const SubsPageTv({super.key});

  @override
  State<SubsPageTv> createState() => _SubsPageTvState();
}

/// 订阅卡片上能拿焦点的三处
enum _Part { card, update, delete }

class _SubsPageTvState extends State<SubsPageTv> {
  /// 各订阅卡片和它两颗胶囊的焦点，按订阅记：方向键按订阅的先后找下一项，
  /// 删掉一个订阅时要把焦点交给它旁边的那一项
  final Map<int, FocusNode> _cards = {};
  final Map<int, FocusNode> _updates = {};
  final Map<int, FocusNode> _deletes = {};

  /// 「添加订阅」的焦点：往上回到最后一张卡片。确认键和卡片、胶囊一样不连发：
  /// 删掉最后一个订阅时焦点交给它，在确认框的「删除」上按住的连发会把扫码页打开；
  /// 在它上面按住时，连发会落到扫码页上
  late final FocusNode _add = FocusNode(
    debugLabel: 'tv-subs-add',
    onKeyEvent: (_, event) {
      if (_activateKeys.contains(event.logicalKey)) {
        if (event is KeyRepeatEvent) return KeyEventResult.handled;
        if (event is KeyDownEvent) _held = event.physicalKey;
        return KeyEventResult.ignored;
      }
      final ids = context.read<SubsCubit>().state.profileIds;
      if (event is KeyUpEvent || event.logicalKey != LogicalKeyboardKey.arrowUp || ids.isEmpty) {
        return KeyEventResult.ignored;
      }
      _moveTo(_node(_Part.card, ids.last), up: true);
      return KeyEventResult.handled;
    },
  );

  Map<int, FocusNode> _mapOf(_Part part) => switch (part) {
        _Part.card => _cards,
        _Part.update => _updates,
        _Part.delete => _deletes,
      };

  FocusNode _node(_Part part, int id) => _mapOf(part).putIfAbsent(
        id,
        () => FocusNode(
          debugLabel: 'tv-sub-${part.name}-$id',
          onKeyEvent: (_, event) => _onKey(part, id, event),
        ),
      );

  /// 触发确认的键（和 App 默认的确认键快捷键一致）
  static final Set<LogicalKeyboardKey> _activateKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  };

  /// 在这一页的卡片、胶囊或「添加订阅」上按下、还没松开的确认键
  PhysicalKeyboardKey? _held;

  /// 在卡片或胶囊上按住确认键时，丢掉它的连发，直到松开：
  /// - 别的订阅按下去就成了当前订阅，连发会接着按「当前订阅 = 更新」把它更新一次；
  /// - 「删除」按下去打开确认框，焦点到「取消」上，连发会把确认框关掉再打开，来回闪；
  /// - 「更新」很快失败时，连发会一次次重新发起。
  /// 要在焦点派发之前拦：连发到的是确认框里的「取消」，或者冒泡到 App 默认的确认键快捷键上。
  /// 连发落到卡片或胶囊上的情况（按下是在别处）由 [_onKey] 拦。
  KeyEventResult _dropHeldRepeats(KeyEvent event) {
    // 新按下一个确认键时先清掉旧记录（上一次松开没被看到时，不让它一直拦着）；
    // 按在这一页的卡片或胶囊上时，[_onKey] 随后会重新记下
    if (event is KeyDownEvent && _activateKeys.contains(event.logicalKey)) {
      _held = null;
      return KeyEventResult.ignored;
    }
    if (_held == null || event.physicalKey != _held) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      _held = null;
      return KeyEventResult.ignored;
    }
    return event is KeyRepeatEvent ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_dropHeldRepeats);
    FocusManager.instance.addListener(_onFocusChange);
  }

  /// 焦点现在是不是在这一页的某一项上；还没有落进来过时是 null
  bool? _focusInPage;

  /// 焦点从这一页外面落到某一项上（打开这一页，或者从扫码页、删除确认框、别的分支回来）时，
  /// 这一项可能在一屏以外：焦点框不会自己把列表带过去，要滚到它，屏幕上才看得到焦点。
  /// 在这一页里面走的时候由方向键各自滚动，这里不管。
  void _onFocusChange() {
    final inPage = _focusedItem != null;
    if (inPage == _focusInPage) return;
    final first = _focusInPage == null;
    if (!inPage) {
      if (!first) _focusInPage = false;
      return;
    }
    _focusInPage = true;
    if (first) {
      _revealFocus();
      return;
    }
    // 离开期间订阅可能多了、少了：等列表按现在的订阅排好，才知道这一项在哪里
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _revealFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// 拿着焦点的那一项（卡片、胶囊或「添加订阅」）；焦点不在这一页里时是 null
  BuildContext? get _focusedItem {
    final focused = FocusManager.instance.primaryFocus;
    final inPage = focused != null &&
        (focused == _add || _Part.values.any((part) => _mapOf(part).containsValue(focused)));
    final item = inPage ? focused.context : null;
    return item != null && item.mounted ? item : null;
  }

  /// [item] 所在的整张卡片；不在卡片里（「添加订阅」）时是它自己
  BuildContext _cardOf(BuildContext item) {
    BuildContext card = item;
    item.visitAncestorElements((element) {
      if (element.widget is! _SubCard) return true;
      card = element;
      return false;
    });
    return card;
  }

  /// 拿着焦点的 [item] 要露出哪一块：焦点在胶囊上时是这颗胶囊，在卡片上时是整张卡片
  BuildContext _targetOf(BuildContext item) =>
      item.findAncestorWidgetOfExactType<_ActionChip>() != null ? item : _cardOf(item);

  /// [item] 的上边贴着列表上边、下边贴着列表下边时，列表各滚到哪里；上下各算上拿到焦点放大的那一点
  ({double top, double bottom})? _revealRange(BuildContext item) {
    final box = item.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (box is! RenderBox || viewport == null) return null;
    final rect = (Offset.zero & box.size).inflate(TvStyle.focusGrowRoomY);
    return (
      top: viewport.getOffsetToReveal(box, 0, rect: rect).offset,
      bottom: viewport.getOffsetToReveal(box, 1, rect: rect).offset,
    );
  }

  /// 订阅的内容变了（更新失败时卡片多出一行）、订阅多了或少了（删除当前订阅要先写好配置，
  /// 焦点交出去以后过一会儿卡片才消失），拿着焦点的那一项可能被挤出屏幕：
  /// 原来整块看得见的，等这一帧排好后滚到仍然整块看得见。原来就不在屏幕里的（列表被滚开了）不动。
  void _keepFocusShown() {
    final item = _focusedItem;
    if (item == null) return;
    final position = Scrollable.maybeOf(item)?.position;
    final range = _revealRange(_targetOf(item));
    if (position == null || range == null) return;
    final shown = range.top >= position.pixels - precisionErrorTolerance &&
        range.bottom <= position.pixels + precisionErrorTolerance;
    if (!shown) return;
    // 重建这一页：「添加订阅」拿着焦点时由 [TvListEdge] 滚到底
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final item = mounted ? _focusedItem : null;
      if (item != null && item != _add.context) _scrollIntoView(item);
    });
  }

  /// 拿着焦点的那一项没有整块露出来时，滚到它
  void _revealFocus() {
    final item = _focusedItem;
    if (item == null) return;
    // 滚到整张卡片：焦点只在卡片左边的正文上，右边那列胶囊可能比正文高
    final card = _cardOf(item);
    final position = Scrollable.maybeOf(card)?.position;
    final range = _revealRange(_targetOf(item));
    if (position == null || range == null) return;
    // 本来就整块看得见时不滚；要滚就滚到中间，上下都露出相邻的卡片，不贴着屏幕的边
    final belowTop = range.top >= position.pixels - precisionErrorTolerance;
    final aboveBottom = range.bottom <= position.pixels + precisionErrorTolerance;
    if (belowTop && aboveBottom) return;
    Scrollable.ensureVisible(card, alignment: 0.5);
  }

  /// 方向键按订阅的先后走，不按几何猜（胶囊和卡片在同一行里，几何上离得近的不一定是要去的）：
  /// - 卡片：→ 到「更新」，↑↓ 到上一张、下一张卡片（最后一张往下是「添加订阅」）；
  /// - 「更新」「删除」：← 回卡片，↑↓ 在胶囊这一列里走（跨到相邻卡片的胶囊，
  ///   最下面的「删除」往下是「添加订阅」，最上面的「更新」往上停住），→ 停住。
  KeyEventResult _onKey(_Part part, int id, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // 确认键的连发到了卡片或胶囊上一律不算数，不管是在哪里按下的：在确认框的「删除」上按住，
    // 删掉以后焦点交给旁边的卡片，连发会把它设为当前；在「取消」上按住，焦点回到「删除」胶囊，
    // 连发会把确认框再打开
    if (event is KeyRepeatEvent && _activateKeys.contains(event.logicalKey)) return KeyEventResult.handled;
    if (event is KeyDownEvent && _activateKeys.contains(event.logicalKey)) {
      // 记下按住的是哪个键：松开之前它的连发都不算数（见 [_dropHeldRepeats]）
      _held = event.physicalKey;
      return KeyEventResult.ignored;
    }
    final ids = context.read<SubsCubit>().state.profileIds;
    final i = ids.indexOf(id);
    if (i < 0) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final up = key == LogicalKeyboardKey.arrowUp;
    final down = key == LogicalKeyboardKey.arrowDown;
    final left = key == LogicalKeyboardKey.arrowLeft;
    final right = key == LogicalKeyboardKey.arrowRight;
    FocusNode? next(_Part part) => i + 1 < ids.length ? _node(part, ids[i + 1]) : _add;
    final FocusNode? target = switch (part) {
      _Part.card when right => _node(_Part.update, id),
      _Part.card when down => next(_Part.card),
      _Part.card when up && i > 0 => _node(_Part.card, ids[i - 1]),
      _Part.update when left => _node(_Part.card, id),
      _Part.update when down => _node(_Part.delete, id),
      _Part.update when up => i > 0 ? _node(_Part.delete, ids[i - 1]) : _node(_Part.update, id),
      _Part.delete when left => _node(_Part.card, id),
      _Part.delete when up => _node(_Part.update, id),
      _Part.delete when down => next(_Part.update),
      _Part.update || _Part.delete when right => _node(part, id),
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    if (!target.hasPrimaryFocus) _moveTo(target, up: up);
    return KeyEventResult.handled;
  }

  /// 交出焦点并把它滚进屏幕（和框架的方向遍历一样：往上走时露出上沿，往下走时露出下沿）。
  /// 放大多出来的一点也要露出来，否则描边会被切掉；走到卡片上时露出整张卡片：
  /// 焦点只在卡片左边的正文上，只露出正文的话，卡片的下边还在屏幕外面。
  void _moveTo(FocusNode node, {required bool up}) {
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      node,
      alignmentPolicy: up ? ScrollPositionAlignmentPolicy.keepVisibleAtStart : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    final item = node.context;
    // 「添加订阅」是最后一项，由 [TvListEdge] 滚到底
    if (item != null && node != _add) _scrollIntoView(item);
  }

  /// [item]（卡片或胶囊）没有整块露出来时，滚到刚好整块露出来
  void _scrollIntoView(BuildContext item) {
    final position = Scrollable.maybeOf(item)?.position;
    final range = _revealRange(_targetOf(item));
    if (position == null || range == null) return;
    // 卡片比一屏还高时（字号很大）露出的是上沿
    final double offset = math.min(math.max(position.pixels, range.bottom), range.top);
    if (offset != position.pixels) {
      position.jumpTo(offset.clamp(position.minScrollExtent, position.maxScrollExtent));
    }
  }

  /// 删掉 [id] 之前把焦点交给它后面的那个订阅，没有后面的交给前面的，一个都不剩时交给「添加订阅」。
  /// 不这样做的话，拿着焦点的那一项被删掉以后焦点只剩在页面上，屏幕上看不到焦点，确认键也没有反应。
  void _focusNeighbourOf(int id) {
    final ids = context.read<SubsCubit>().state.profileIds;
    final index = ids.indexOf(id);
    if (index < 0) return;
    final neighbour = index + 1 < ids.length
        ? ids[index + 1]
        : index > 0
            ? ids[index - 1]
            : null;
    (neighbour == null ? _add : _node(_Part.card, neighbour)).requestFocus();
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_dropHeldRepeats);
    FocusManager.instance.removeListener(_onFocusChange);
    for (final part in _Part.values) {
      for (final node in _mapOf(part).values) {
        node.dispose();
      }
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
    final gone = <FocusNode>[
      for (final part in _Part.values)
        for (final id in _mapOf(part).keys.where((id) => !state.profileIds.contains(id)).toList())
          _mapOf(part).remove(id)!,
    ];
    if (gone.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final node in gone) {
          node.dispose();
        }
      });
    }
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).subscriptions),
      // 订阅拼成一组拼块（和手机订阅页一样），「添加订阅」另成一组。
      // 不用按需建的列表：当前订阅是默认焦点，它在一屏以外时也要已经建好，焦点才落得上去
      body: MultiBlocListener(
        listeners: [
          BlocListener<SubscriptionItemCubit, SubscriptionItemsState>(listener: (_, _) => _keepFocusShown()),
          BlocListener<SubsCubit, SubsState>(listener: (_, _) => _keepFocusShown()),
        ],
        child: ListView(
          // 底部多留一些，最后一项拿到焦点时不贴着屏幕底边；上面留出拿到焦点放大的那一点，最上面的卡片不被切掉
          padding: const EdgeInsets.fromLTRB(TvStyle.pageX, TvStyle.focusGrowRoomY, TvStyle.pageX, TvStyle.pageBottom),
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
                          focusNode: _node(_Part.card, id),
                          updateNode: _node(_Part.update, id),
                          deleteNode: _node(_Part.delete, id),
                          beforeDelete: () => _focusNeighbourOf(id),
                        ),
                ]),
              ),
            TvTileColumn(tiles: [(r) => TvListEdge(last: true, child: _WebImportEntry(radius: r, focusNode: _add))]),
          ],
        ),
      ),
    );
  }
}

/// 添加订阅（打开「用手机添加订阅」页）：面板色的一行，前面一个深蓝的圆形「+」（和手机「添加订阅」的样子一样），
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

/// 订阅卡片：左边名称、节点数和上次更新，中间剩余流量和到期两格读数（和手机同一种读数），
/// 最右边竖排「更新」「删除」两颗胶囊。当前订阅是深蓝的整块并写着「当前」。
///
/// 确认键：别的订阅设为当前，当前订阅更新（更新中再按不重复发起）。胶囊和卡片是并排的
/// 两个焦点：胶囊拿着焦点时卡片不画描边，看得出确认键按下去是哪一项。
///
/// 当前标记与描边挂在卡片框架上，不依赖订阅数据；中部内容 provider
/// 依赖 MMKV / 文件系统，测试或数据缺失时 AsyncError/loading 一律渲染
/// 占位 '--'，不得让错误冒泡（同 TV 首页订阅摘要）。占位态仍有两颗胶囊——
/// 数据损坏的订阅需要经「删除」恢复。
class _SubCard extends StatelessWidget {
  const _SubCard({
    super.key,
    required this.profileId,
    required this.isCurrent,
    required this.radius,
    required this.focusNode,
    required this.updateNode,
    required this.deleteNode,
    required this.beforeDelete,
  });

  final int profileId;
  final bool isCurrent;
  final BorderRadius radius;
  final FocusNode focusNode;
  final FocusNode updateNode;
  final FocusNode deleteNode;

  /// 确认删除以后、真正删掉之前调用：把焦点交给旁边的那一项
  final VoidCallback beforeDelete;

  /// 正在更新（不是第一次读入）：这时再按「更新」不重复发起
  static bool _updating(SubscriptionItemEntry? entry) =>
      entry != null && !entry.isLoading && entry.syncStatus == SyncStatus.loading;

  /// 没有读出来的配置：写「更新后可用」，按确认键先更新，换成当前的也连不上
  bool _missing(SubscriptionItemEntry? entry) =>
      entry != null && !entry.isLoading && entry.singBox == null && profileOfItem(entry, profileId) != null;

  /// 更新这个订阅。失败不弹提示条：卡片上自己会留一行「更新失败：原因」。
  /// 已经在更新时什么都不做（按钮不变成按不了：拿着焦点的项变成按不了会丢焦点）。
  void _sync(BuildContext context) {
    final items = context.read<SubscriptionItemCubit>();
    if (_updating(items.state.entryOf(profileId))) return;
    // 内部自捕获异常，此处无需 await
    items.sync(profileId, toast: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final updating = context.select<SubscriptionItemCubit, bool>(
      (cubit) => _updating(cubit.state.entryOf(profileId)),
    );
    final content = Builder(
      builder: (context) {
        final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
          (cubit) => cubit.state.items[profileId],
        );
        final profile = entry == null || entry.isLoading ? null : profileOfItem(entry, profileId);
        if (entry == null || profile == null) {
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
        return NewDayBuilder(builder: (context, now) => _buildContent(context, entry.copyWith(profile: profile), now));
      },
    );
    final chipWidth = _ActionChip.widthFor(context, [l10n.tvSubUpdate, l10n.tvSubUpdating, l10n.delete]);
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, child) => TvSurface(
        focused: focusNode.hasFocus,
        selected: isCurrent,
        radius: radius,
        child: child!,
      ),
      child: Row(
        children: [
          Expanded(
            // 当前订阅是这一页的默认焦点
            child: TvDefaultFocus(
              enabled: isCurrent,
              child: _CardFocus(
                focusNode: focusNode,
                onActivate: () =>
                    isCurrent || _missing(context.read<SubscriptionItemCubit>().state.entryOf(profileId))
                    ? _sync(context)
                    : context.read<SubsCubit>().select(profileId),
                child: Padding(padding: const EdgeInsets.fromLTRB(24, 18, 16, 18), child: content),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ActionChip(
                  key: ValueKey('tv-sub-update-$profileId'),
                  focusNode: updateNode,
                  width: chipWidth,
                  label: updating ? l10n.tvSubUpdating : l10n.tvSubUpdate,
                  semanticsLabel: updating ? l10n.a11ySyncing : l10n.syncSubscription,
                  onActivate: () => _sync(context),
                ),
                const SizedBox(height: 8),
                _ActionChip(
                  key: ValueKey('tv-sub-delete-$profileId'),
                  focusNode: deleteNode,
                  width: chipWidth,
                  label: l10n.delete,
                  semanticsLabel: l10n.deleteSubscription,
                  onActivate: () => _confirmDelete(
                    context,
                    profileOfItem(context.read<SubscriptionItemCubit>().state.entryOf(profileId), profileId)?.name,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// data 态内容：左边名称、节点数和上次更新（更新中、更新失败写在下面），右边两格读数
  Widget _buildContent(BuildContext context, SubscriptionItemEntry data, DateTime now) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final profile = data.profile!;
    final missing = _missing(data);
    final ink = isCurrent ? tone.onSel : tone.ink;
    final mut = isCurrent ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    final summary = summarizeSubscription(
      usedBytes: data.usedData,
      totalBytes: data.totalData,
      expireAt: expiryDate(profile.expireAt),
      now: now,
    );
    return Row(
      // 两段各自在行里上下居中：更新失败多一行字时也一样
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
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
                missing
                    ? l10n.configFileMissing
                    : l10n.proxiesAndUpdated(
                        '${profile.outboundsCount ?? '--'}',
                        profile.lastUpdated?.formatToMinute() ?? '--',
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: TvStyle.caption, color: mut),
              ),
              // 更新中只由「更新中」那颗胶囊表示：这里多一行转圈，文字会上下跳
              // 读不出配置本身不算更新失败，更新失败了照常写原因
              if (data.syncStatus == SyncStatus.error && (!missing || data.failure != null)) ...[
                const SizedBox(height: 8),
                SyncNote(
                  status: data.syncStatus,
                  failure: data.failure,
                  nodes: data.failureNodes,
                  color: mut,
                  badColor: isCurrent ? tone.slowOnSel : tone.bad,
                  fontSize: TvStyle.caption,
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
            scale: TvStyle.readoutScale,
            color: ink,
            mutedColor: mut,
            alarmColor: isCurrent ? tone.slowOnSel : tone.bad,
          ),
        ),
      ],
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
          // 标题写着删哪一个，正文只写后果（和手机、电脑一样）
          title: Text(
            name == null ? l10n.confirmDelete : l10n.deleteNamedTitle(shortName(name)),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: TvScrollText(
                    child: Text(
                      l10n.cannotUndo,
                      style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: AppTone.of(dialogContext).ink),
                    ),
                  ),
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
                // 「删除」单独一块，不和「取消」拼在一起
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

/// 卡片本身的焦点：确认键、点击都触发 [onActivate]。描边由外面的整块卡片按这个焦点画
/// （卡片和它的胶囊是并排的两个焦点，所以不用 `TvCard`：那样胶囊会落在卡片的焦点下面）。
class _CardFocus extends StatelessWidget {
  const _CardFocus({required this.focusNode, required this.onActivate, required this.child});

  final FocusNode focusNode;
  final VoidCallback onActivate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      focusNode: focusNode,
      // 遥控器 OK 键在 Android 上映射为 Enter/Select；键盘测试用空格（同 TvCard）
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onActivate()),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          focusNode.requestFocus();
          onActivate();
        },
        child: child,
      ),
    );
  }
}

/// 卡片最右边的一颗胶囊（「更新」「删除」）。两颗一样宽：按几种写法里最长的那个留宽度，
/// 「更新」变成「更新中」时不变宽，卡片里的读数不跟着挪。底色用页面色（`page`）：
/// 用面板色会和卡片混在一起；深蓝的当前订阅上也是这个颜色。
/// 胶囊拿到焦点时底色不变，只画描边。
class _ActionChip extends StatelessWidget {
  const _ActionChip({
    super.key,
    required this.focusNode,
    required this.width,
    required this.label,
    required this.semanticsLabel,
    required this.onActivate,
  });

  final FocusNode focusNode;
  final double width;
  final String label;

  /// 读屏念的说法：胶囊上的字很短，读屏要说全是对订阅做什么
  final String semanticsLabel;
  final VoidCallback onActivate;

  static const double _padX = 18;
  static const TextStyle _style = TextStyle(fontSize: TvStyle.body, fontWeight: FontWeight.w700, height: 1.25);

  /// 胶囊的宽度：[labels] 里最长的那个（按当前字号量）加左右内边距
  static double widthFor(BuildContext context, List<String> labels) {
    final style = DefaultTextStyle.of(context).style.merge(_style);
    var widest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return (widest + _padX * 2).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TvCard(
      focusNode: focusNode,
      capsule: true,
      color: tone.page,
      minHeight: TvStyle.chipHeight,
      padding: const EdgeInsets.symmetric(vertical: 8),
      onActivate: onActivate,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: width,
            child: Semantics(
              label: semanticsLabel,
              excludeSemantics: true,
              child: Text(label, maxLines: 1, textAlign: TextAlign.center, style: _style.copyWith(color: tone.ink)),
            ),
          ),
        ],
      ),
    );
  }
}

/// 占位内容：loading / error 态渲染 '--'（卡片框架仍可聚焦，两颗胶囊仍可用）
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

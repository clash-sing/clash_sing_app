import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/data/models/app_package_model.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show ProxyStarted, ProxyStarting;
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/note_with_controls.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:material_ui/material_ui.dart';

/// 分应用代理：先选方式（关闭 / 白名单 / 黑名单），再勾应用，最后点底部的「保存」。
///
/// 选中的应用是深蓝。改动要保存才生效；保存后给出提示并回到上一页。
/// 重新连接，让改过的设置生效：和附加规则页的「重新连接」同一条路
/// （重新合并当前订阅的配置；这时连着就重载内核）。
Future<void> reconnectCurrentProfile() async {
  if (!sl.isRegistered<ProfileCubit>()) return;
  final cubit = sl<ProfileCubit>();
  final id = cubit.state.profileId;
  if (id > 0) await cubit.select(id);
}

class SplitTunnelingPageMobile extends StatefulWidget {
  const SplitTunnelingPageMobile({super.key, this.onReconnect});

  /// 保存后提示里的「重新连接」做什么；不传就是 [reconnectCurrentProfile]。测试用。
  final Future<void> Function()? onReconnect;

  @override
  State<SplitTunnelingPageMobile> createState() => _SplitTunnelingPageMobileState();
}

class _SplitTunnelingPageMobileState extends State<SplitTunnelingPageMobile> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  // 整页只有一个滚动：顶部那一块（标题、方式、说明和搜索框）是它最上面的一段，高度够时钉住不动，
  // 矮屏时跟着列表滚走、只钉住搜索框（见 [_PageHead]）。换排法不换滚动，列表停在原处。
  final _scroll = ScrollController();
  final _headSliverKey = GlobalKey();
  final _noteKey = GlobalKey();

  // 上一次检查时的样子：用来认出「刚拿到焦点」「刚换成矮屏的排法」「正文刚变矮」
  bool _hadFocus = false;
  bool _wasPinnedAll = true;
  double? _lastViewport;
  double? _lastMaxExtent;

  // 这次有焦点以来对齐过搜索框，之后手指没有拖过：搜到的变少、滚动位置被夹到内容末尾以后，
  // 结果再变多时补回对齐的位置
  bool _aligned = false;

  static const _listBottom = 12.0;

  static const _modes = [SplitTunnelingMode.off, SplitTunnelingMode.whitelist, SplitTunnelingMode.blacklist];

  static const _searchRadius = BorderRadius.vertical(
    top: Radius.circular(Tiles.outer),
    bottom: Radius.circular(Tiles.inner),
  );
  static const _searchShape = OutlineInputBorder(borderSide: BorderSide.none, borderRadius: _searchRadius);

  Widget _pill(String label, VoidCallback? onTap) {
    final tone = AppTone.of(context);
    return Capsule(
      size: CapsuleSize.action,
      color: tone.card,
      onTap: onTap,
      child: CapsuleLabel(label, size: CapsuleSize.action, color: onTap == null ? tone.mut : tone.ink),
    );
  }

  /// 方式三格下面那一行说明。
  ///
  /// 白名单并且一个应用都没选时换一句：这时所有应用都走代理，不是都不走。依据是插件
  /// `flutter_sing_box` 的 `VPNService.kt`：白名单模式下只有 `perAppProxyIncludeList` 不是空的
  /// 才调 `addAllowedApplication`；是空的就什么都不加，等于没有分应用。只说明，不拦保存。
  String _modeNote(SplitTunnelingState state, S l10n) => switch (state.mode) {
    SplitTunnelingMode.off => l10n.splitOffDesc,
    SplitTunnelingMode.whitelist =>
      state.selectedPackages.isEmpty ? l10n.whitelistNoneSelected : l10n.whitelistDesc,
    SplitTunnelingMode.blacklist => l10n.blacklistDesc,
  };

  SplitTunnelingMode? _savedMode;
  Set<String>? _savedPackages;

  /// 有没有没保存的修改。
  bool _dirty(SplitTunnelingState state) =>
      _savedMode != null &&
      (state.mode != _savedMode || !setEquals(state.selectedPackages, _savedPackages));

  Future<void> _confirmLeave() async {
    final l10n = S.of(context);
    final leave = await showConfirmSheet(
      context,
      title: l10n.discardChangesTitle,
      message: l10n.discardChangesMessage,
      confirmLabel: l10n.discard,
      cancelLabel: l10n.keepEditing,
      destructive: true,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  void _save(SplitTunnelingCubit cubit, S l10n) {
    cubit.save();
    // 连着：新的设置要重新连接才生效，提示里带上「重新连接」，不用再去找地方断开重连。
    // 正在连：同一句话，但不给按钮——那条路只在已经连上时重载内核，这时点了没有效果。
    // 没连：下次连接自然就是新的，只说「已保存」
    final proxyState = sl.isRegistered<VpnBloc>() ? sl<VpnBloc>().state.proxyState : null;
    if (proxyState is ProxyStarted) {
      final reconnect = widget.onReconnect ?? reconnectCurrentProfile;
      SnackBarUtil.show(
        l10n.savedReconnect,
        action: SnackBarAction(
          label: l10n.reconnect,
          // 这时页面已经返回了：出错（重新合并配置失败）不能漏成未处理的异常，用提示条报出来
          onPressed: () => unawaited(
            Future<void>.sync(reconnect).catchError((Object e, StackTrace s) {
              AppLogger.w('分应用代理保存后重新连接失败', tag: 'SplitTunneling', error: e, stackTrace: s);
              SnackBarUtil.showError(l10n.connectFailedWith(VpnErrorText.reasonOf(e.toString())));
            }),
          ),
        ),
      );
    } else if (proxyState is ProxyStarting) {
      SnackBarUtil.show(l10n.savedReconnect);
    } else {
      SnackBarUtil.show(l10n.saved);
    }
    // 已经保存了：直接返回，不再问「放弃修改？」
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_scheduleReveal);
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_scheduleReveal);
    _searchFocus.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleReveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// 矮屏的排法里搜索框有焦点时，让搜索框和搜到的结果看得见：只在刚拿到焦点、刚换成矮屏的排法、
  /// 正文刚变矮（键盘弹出、输入法变高）这几个时候往下滚一次；正文变高、手指滚过以后都不往回拉。
  /// 往下滚到搜索框上面露出「已选、全选、清空」那一行（全选配合搜索用）；那样放不下一行应用时，
  /// 只露搜索框。已经滚过这个位置（在看下面的结果）就不动。
  ///
  /// 对齐以后搜到的变少（搜不到、只剩几项），内容比对齐的位置短，滚动位置被夹到内容末尾；结果再变多时
  /// 补回对齐的位置（内容仍然不够长就先到末尾），不然第一项只露出一小截。手指拖过以后不补。
  void _reveal() {
    final head = _headSliverKey.currentContext?.findRenderObject();
    if (!mounted || !_scroll.hasClients || head is! _RenderPageHead || head.geometry == null) return;
    final position = _scroll.position;
    final viewport = position.viewportDimension;
    final maxExtent = position.maxScrollExtent;
    final focused = _searchFocus.hasFocus;
    final pinnedAll = head.pinnedAll;
    final shrunk = _lastViewport != null && viewport < _lastViewport!;
    final grew = _lastMaxExtent != null && maxExtent > _lastMaxExtent!;
    final active = focused && !pinnedAll && head.tailExtent > 0;
    final trigger = active && (!_hadFocus || _wasPinnedAll || shrunk);
    final restore = active && _aligned && grew;
    _hadFocus = focused;
    _wasPinnedAll = pinnedAll;
    _lastViewport = viewport;
    _lastMaxExtent = maxExtent;
    if (trigger) {
      _aligned = true;
    } else if (!active) {
      _aligned = false;
    }
    if (!trigger && !restore) return;
    final note = _noteKey.currentContext?.size?.height ?? 0;
    final row = _AppItem.extentFor(MediaQuery.textScalerOf(context)) + Tiles.gap;
    final target = viewport - head.tailExtent - note >= row ? head.headExtent - note : head.headExtent;
    if (position.pixels < target) position.jumpTo(target.clamp(position.minScrollExtent, maxExtent));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SplitTunnelingCubit>().state;
    final cubit = context.read<SplitTunnelingCubit>();
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final q = _query.trim().toLowerCase();
    final apps = q.isEmpty
        ? state.appList
        : [
            for (final a in state.appList)
              if (a.appName.toLowerCase().contains(q) || a.packageName.toLowerCase().contains(q)) a,
          ];
    // 记下打开时的设置：用来判断有没有没保存的修改
    if (!state.isLoading && _savedMode == null) {
      _savedMode = state.mode;
      _savedPackages = Set.of(state.selectedPackages);
    }
    return PopScope(
      // 没有修改：直接返回。有修改：先问一句
      canPop: !_dirty(state),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
      // 保存只有一个入口：底部的整行按钮
      bottomNavigationBar: MobileContent(shrinkHeight: true, child: SafeArea(
        child: Padding(
          // 搜索时键盘开着：保存按钮跟着键盘上移，不被盖住
          padding: EdgeInsets.fromLTRB(14, 6, 14, 10 + MediaQuery.viewInsetsOf(context).bottom),
          child: PressScale(
            child: FilledButton(
              key: const ValueKey('save-split-tunneling'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              onPressed: state.isLoading ? null : () => _save(cubit, l10n),
              child: CjkLift(text: l10n.save, fontSize: 14, child: Text(l10n.save)),
            ),
          ),
        ),
      )),
      body: MobileContent(child: SafeArea(
        bottom: false,
        child: _body(context, state, cubit, l10n, tone, apps),
      )),
    ),
    );
  }

  /// 正文：顶部那一块加应用列表，在同一个滚动里。高度够放下顶部那一块再加两行应用时，顶部那一块钉住，
  /// 只有列表在下面滚（和原来一样）；矮屏（手机横屏、键盘弹出）放不下时，顶部那一块跟着列表滚走，
  /// 只钉住搜索框，不溢出，也不把搜索框挤没。
  Widget _body(
    BuildContext context,
    SplitTunnelingState state,
    SplitTunnelingCubit cubit,
    S l10n,
    AppTone tone,
    List<AppPackageModel> apps,
  ) {
    final off = state.mode == SplitTunnelingMode.off;
    final listed = !state.isLoading && state.error == null && !off;
    final labels = [l10n.off, l10n.whitelist, l10n.blacklist];
    // 钉住的部分盖在滚上来的应用上面：铺上和页面一样的底色
    final page = Theme.of(context).scaffoldBackgroundColor;
    final head = ColoredBox(
      color: page,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 6),
            child: PageTitle(
              title: l10n.splitTunneling,
              leading: RoundIconButton(
                icon: CsIcons.arrowBack,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: SlideGrid(
              key: const ValueKey('split-mode'),
              count: 3,
              columns: 3,
              itemHeight: pointerExtent(48),
              selected: _modes.indexOf(state.mode).clamp(0, 2),
              labelOf: (i) => labels[i],
              onSelect: (i) => cubit.updateMode(_modes[i]),
              itemBuilder: (context, i, selected) =>
                  FitLabel(labels[i], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
          // 这一种方式是什么意思、选了几个：读数，直接写在页面上
          Padding(
            key: _noteKey,
            padding: const EdgeInsets.fromLTRB(20, 8, 14, 6),
            child: NoteWithControls(
              note: Text(
                _modeNote(state, l10n),
                style: TextStyle(fontSize: 11, color: tone.mut),
              ),
              controls: off
                  ? null
                  // 字号很大、屏很窄时整组一起缩小，不溢出
                  : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            '${l10n.selected} ${state.selectedPackages.length}',
                            // 等宽数字：个数变了，右边两颗胶囊不跟着挪
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tone.ink,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 「全选」只选当前列出的（搜索过就是搜到的那些）
                        _pill(
                          l10n.selectAllShown,
                          apps.isEmpty ? null : () => cubit.selectAll([for (final a in apps) a.packageName]),
                        ),
                        const SizedBox(width: 4),
                        _pill(l10n.clearSelection, state.selectedPackages.isEmpty ? null : cubit.clearSelection),
                      ],
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
    final Widget? message = state.isLoading
        ? const Center(child: CircularProgressIndicator())
        : state.error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(state.error!, textAlign: TextAlign.center, style: TextStyle(color: tone.bad)),
            ),
          )
        : off
        ? const SizedBox.shrink()
        : apps.isEmpty
        ? Center(child: Text(l10n.noMatchingApps, style: TextStyle(fontSize: 12, color: tone.mut)))
        : null;
    Widget item(BuildContext context, int index) {
      final app = apps[index];
      // 勾选 / 取消时新的样子从手指落下的地方铺开：底色和字一起换
      return SelectionReveal(
        key: ValueKey(app.packageName),
        selected: state.selectedPackages.contains(app.packageName),
        builder: (context, selected) => _AppItem(
          appPackage: app,
          isSelected: selected,
          // 上面接着搜索框，所以第一块的上角是小圆角
          radius: tileRadius(index: index, count: apps.length, joinTop: true),
          onTap: () => cubit.toggleApp(app.packageName),
        ),
      );
    }

    // 两行应用：一行最矮 56，字号放大时跟着放大（缩小时不变）
    final row = _AppItem.extentFor(MediaQuery.textScalerOf(context));
    return NotificationListener<ScrollMetricsNotification>(
      // 正文的高度变了（键盘、转屏、分屏）或内容变了：看要不要让搜索框露出来
      onNotification: (n) {
        if (n.depth == 0) _scheduleReveal();
        return false;
      },
      child: NotificationListener<ScrollStartNotification>(
      // 手指拖动列表：以后按手指的位置，结果恢复时不再补对齐
      onNotification: (n) {
        if (n.depth == 0 && n.dragDetails != null) _aligned = false;
        return false;
      },
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          _PageHead(
            key: _headSliverKey,
            minListExtent: 2 * row + Tiles.gap + _listBottom,
            head: head,
            tail: listed ? ColoredBox(color: page, child: _searchField(l10n, tone)) : null,
          ),
          if (message != null)
            SliverFillRemaining(hasScrollBody: false, child: message)
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, _listBottom),
              sliver: SliverList.separated(
                itemCount: apps.length,
                separatorBuilder: (context, index) => const SizedBox(height: Tiles.gap),
                itemBuilder: item,
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _searchField(S l10n, AppTone tone) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, Tiles.gap),
      // 聚焦是整块一圈的深蓝框，圆角跟这一块走（主题里默认的焦点框是 8 的圆角，对不上）
      child: FieldFrame(
        radius: _searchRadius,
        child: TextField(
        controller: _search,
        focusNode: _searchFocus,
        onChanged: (v) => setState(() => _query = v),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          filled: true,
          fillColor: tone.card,
          hintText: l10n.searchApps,
          hintStyle: TextStyle(fontSize: 14, color: tone.mut),
          contentPadding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          // 只用来给底色定圆角，不画线
          border: _searchShape,
          enabledBorder: _searchShape,
          focusedBorder: _searchShape,
        ),
      ),
      ),
    );
  }
}

class _AppItem extends StatelessWidget {
  const _AppItem({
    required this.appPackage,
    required this.isSelected,
    required this.radius,
    required this.onTap,
  });

  /// 一行应用最矮多高。
  static const double minHeight = 56;

  /// 按系统字号估一行应用的高度：字号放大时跟着放大；缩小时 [Tile] 的最小高度不缩，仍按 [minHeight]。
  static double extentFor(TextScaler scaler) => math.max(minHeight, scaler.scale(minHeight));

  final AppPackageModel appPackage;
  final bool isSelected;
  final BorderRadius radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final ink = isSelected ? tone.onSel : tone.ink;
    final mut = isSelected ? tone.onSel.withValues(alpha: 0.78) : tone.mut;
    return Tile(
      radius: radius,
      color: isSelected ? tone.sel : tone.card,
      selected: isSelected,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      minHeight: minHeight,
      onTap: onTap,
      child: Row(
        children: [
          RepaintBoundary(child: _AppIcon(packageName: appPackage.packageName)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appPackage.appName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink),
                ),
                Text(
                  appPackage.packageName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: mut),
                ),
              ],
            ),
          ),
          if (isSelected) ...[const SizedBox(width: 8), Icon(CsIcons.check, size: 20, color: ink)],
        ],
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.packageName});

  final String packageName;

  @override
  Widget build(BuildContext context) {
    final icon = context.select<SplitTunnelingCubit, Uint8List?>(
      (cubit) => cubit.state.icons[packageName],
    );
    if (icon == null) {
      // 未请求/无图标：首帧后触发懒加载（Cubit 内部按包名去重）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<SplitTunnelingCubit>().loadIcon(packageName);
        }
      });
      return const SizedBox.square(dimension: 36);
    }
    return Image.memory(
      icon,
      width: 36,
      height: 36,
      cacheWidth: 80,
      cacheHeight: 80,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
    );
  }
}

enum _HeadSlot { head, tail }

/// 页面顶部那一块，放在应用列表的同一个滚动里：[head] 是标题、方式和说明，[tail] 是搜索框（不列应用时没有）。
///
/// 正文放得下这一块再加 [minListExtent] 时，整块钉在上面不动，应用从它下面滚过；放不下时（手机横屏、
/// 键盘弹出）[head] 跟着列表滚走，只钉住 [tail]。用哪一种在排版时按这一帧的高度定，不靠上一帧量到的数；
/// 两种排法是同一个滚动，滚动位置一样时列表画在同一个地方，换排法时列表不跳。
class _PageHead extends SlottedMultiChildRenderObjectWidget<_HeadSlot, RenderBox> {
  const _PageHead({super.key, required this.head, required this.tail, required this.minListExtent});

  final Widget head;
  final Widget? tail;
  final double minListExtent;

  @override
  Iterable<_HeadSlot> get slots => _HeadSlot.values;

  @override
  Widget? childForSlot(_HeadSlot slot) => switch (slot) {
    _HeadSlot.head => head,
    _HeadSlot.tail => tail,
  };

  @override
  _RenderPageHead createRenderObject(BuildContext context) => _RenderPageHead(minListExtent);

  @override
  void updateRenderObject(BuildContext context, _RenderPageHead renderObject) {
    renderObject.minListExtent = minListExtent;
  }
}

class _RenderPageHead extends RenderSliver
    with SlottedContainerRenderObjectMixin<_HeadSlot, RenderBox>, RenderSliverHelpers {
  _RenderPageHead(this._minListExtent);

  double _minListExtent;
  set minListExtent(double value) {
    if (value == _minListExtent) return;
    _minListExtent = value;
    markNeedsLayout();
  }

  RenderBox? get _head => childForSlot(_HeadSlot.head);
  RenderBox? get _tail => childForSlot(_HeadSlot.tail);

  /// 标题、方式和说明的高度。
  double get headExtent => _headExtent;
  double _headExtent = 0;

  /// 搜索框的高度；没有搜索框是 0。
  double get tailExtent => _tailExtent;
  double _tailExtent = 0;

  /// 整块都钉住（高度够）；false 是矮屏的排法：只钉住搜索框。
  bool get pinnedAll => _pinnedAll;
  bool _pinnedAll = true;

  /// [_head] 往上移出去了多少。
  double _shift = 0;

  @override
  void performLayout() {
    assert(constraints.axisDirection == AxisDirection.down);
    final box = constraints.asBoxConstraints();
    _head?.layout(box, parentUsesSize: true);
    _tail?.layout(box, parentUsesSize: true);
    _headExtent = _head?.size.height ?? 0;
    _tailExtent = _tail?.size.height ?? 0;
    final total = _headExtent + _tailExtent;
    final offset = constraints.scrollOffset;
    _pinnedAll = constraints.viewportMainAxisExtent >= total + _minListExtent;
    final pinned = _pinnedAll ? total : _tailExtent;
    _shift = _pinnedAll ? 0 : math.min(offset, _headExtent);
    final paintExtent = math.min(math.max(total - offset, pinned), constraints.remainingPaintExtent);
    geometry = SliverGeometry(
      scrollExtent: total,
      paintExtent: paintExtent,
      layoutExtent: clampDouble(total - offset, 0, paintExtent),
      maxPaintExtent: total,
      maxScrollObstructionExtent: pinned,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: total),
      hasVisualOverflow: true,
    );
  }

  @override
  double childMainAxisPosition(RenderBox child) => child == _tail ? _headExtent - _shift : -_shift;

  @override
  double childScrollOffset(RenderObject child) => child == _tail ? _headExtent : 0;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => applyPaintTransformForBoxChild(child, transform);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!geometry!.visible) return;
    for (final child in [_head, _tail]) {
      if (child != null) context.paintChild(child, offset + Offset(0, childMainAxisPosition(child)));
    }
  }

  /// 画着这一块的地方都由它接住：点到空白处也不会落到从下面滚过的应用上。
  @override
  bool hitTestSelf({required double mainAxisPosition, required double crossAxisPosition}) => true;

  @override
  bool hitTestChildren(SliverHitTestResult result, {required double mainAxisPosition, required double crossAxisPosition}) {
    final boxResult = BoxHitTestResult.wrap(result);
    // 搜索框画在上面，先试它
    for (final child in [_tail, _head]) {
      if (child != null &&
          hitTestBoxChild(boxResult, child, mainAxisPosition: mainAxisPosition, crossAxisPosition: crossAxisPosition)) {
        return true;
      }
    }
    return false;
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    // 钉住的部分不算在滚动的内容里（和框架的 PinnedHeaderSliver 一样）
    if (geometry != null && geometry!.layoutExtent < _headExtent + _tailExtent) {
      config.addTagForChildren(RenderViewport.excludeFromScrolling);
    }
  }
}

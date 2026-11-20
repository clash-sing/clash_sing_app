import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面（宽窗口）的侧栏：品牌、五个导航项、底部的状态词和电源键。
///
/// 和手机的悬浮底部栏是同一件东西换了个形状：导航项是一列拼块，选中的是深蓝，换页时
/// 深蓝滑过去；电源键只有这一颗，在侧栏里，所以停在哪一页都能连、能断。
class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({
    super.key,
    required this.index,
    required this.onDestination,
    required this.phase,
    required this.hasSubscription,
    required this.onPower,
    this.onLogs,
  });

  /// 现在在第几页（主页、节点、订阅、附加规则、设置）。
  final int index;
  final ValueChanged<int> onDestination;
  final ConnectionPhase phase;

  /// 没有订阅时电源键变淡，点了去添加订阅。
  final bool hasSubscription;
  final VoidCallback onPower;

  /// 打开日志页。日志是排查问题时反复要看的东西，桌面上不埋在设置里。不给就不显示这一项。
  final VoidCallback? onLogs;

  /// 侧栏的宽度。
  static const double width = 216;

  /// 侧栏四边的留白。
  static const double margin = 12;

  /// 底部那一条（状态词和电源键）的内边距。
  static const double _barPad = 6;

  /// 导航项的行高。
  static const double _itemHeight = 46;

  /// 电源键中心离侧栏左边、窗口下边的距离：连上时底色从这里铺开。
  static const Offset powerCenter = Offset(
    width - margin - _barPad - PowerButton.size / 2,
    margin + _barPad + PowerButton.size / 2,
  );

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final items = [
      (CsIcons.home, CsIconsFilled.home, l10n.navHome),
      (CsIcons.public, CsIconsFilled.public, l10n.navProxies),
      (CsIcons.bookmark, CsIconsFilled.bookmark, l10n.navProfiles),
      (CsIcons.playlistAdd, CsIconsFilled.playlistAdd, l10n.appendRules),
      (CsIcons.settings, CsIconsFilled.settings, l10n.navSettings),
    ];
    final word = switch (phase) {
      ConnectionPhase.idle => l10n.notConnected,
      ConnectionPhase.connecting => l10n.connecting,
      ConnectionPhase.connected => l10n.connected,
      ConnectionPhase.disconnecting => l10n.disconnecting,
      ConnectionPhase.failed => l10n.connectFailed,
    };
    // 安全区在外面：横放的手机、平板侧边有挖孔或系统栏时，侧栏整个让开，自己的宽度不被吃掉
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SafeArea(
      // 靠页面的那一边不让：那一边的安全区归页面
      left: !rtl,
      right: rtl,
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 品牌一行：和页面标题同一条基线
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    SvgPicture.asset(
                      'assets/images/logo.svg',
                      width: 22,
                      height: 22,
                      colorFilter: ColorFilter.mode(tone.sel, BlendMode.srcIn),
                      // 装饰：读屏不停在一张没有名字的图上
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.appTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppType.s16, fontWeight: FontWeight.w700, color: tone.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // 窗口很矮时导航项自己滚，底部那一条不动
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  SlideGrid(
                    count: items.length,
                    selected: index,
                    itemHeight: _itemHeight,
                    labelOf: (i) => items[i].$3,
                    onSelect: onDestination,
                    itemBuilder: (context, i, selected) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Icon(selected ? items[i].$2 : items[i].$1, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              items[i].$3,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: AppType.s14, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                      if (onLogs != null) ...[
                        const SizedBox(height: margin),
                        // 不是一页，是去别处：单独一块，带右箭头
                        Tile(
                          key: const ValueKey('sidebar-logs'),
                          radius: const BorderRadius.all(Radius.circular(Tiles.outer)),
                          minHeight: _itemHeight,
                          padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
                          semanticLabel: l10n.logs,
                          onTap: onLogs,
                          child: Row(
                            children: [
                              Icon(CsIcons.reorder, size: 20, color: tone.mut),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  l10n.logs,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: AppType.s14, fontWeight: FontWeight.w700, color: tone.ink),
                                ),
                              ),
                              Icon(CsIcons.chevronRight, size: 20, color: tone.mut),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: margin),
              // 状态词和电源键：和手机的悬浮栏同一种底、同一颗键
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: tone.bar,
                  shape: const StadiumBorder(),
                  shadows: const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 2, offset: Offset(0, 1)),
                    BoxShadow(color: Color(0x40000000), blurRadius: 28, spreadRadius: -14, offset: Offset(0, 14)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(_barPad),
                  child: Row(
                    children: [
                      const SizedBox(width: 14),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: LayoutBuilder(
                            builder: (context, box) =>
                                StatusWord(word: word, failed: phase == ConnectionPhase.failed, maxWidth: box.maxWidth),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PowerButton(phase: phase, enabled: hasSubscription, onTap: onPower),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 悬浮在内容上面的底部栏：左边是导航，右边是电源键。每一页都相同。
///
/// 导航里选中的一项是深蓝胶囊，图标加名字；其余只有图标。
/// 换页时深蓝的胶囊滑过去，其余图标同时让开。
class FloatingBar extends StatelessWidget {
  const FloatingBar({
    super.key,
    required this.index,
    required this.onDestination,
    required this.phase,
    required this.onPower,
    required this.hasSubscription,
    this.direct = false,
  });

  /// 当前是主框架的第几个分支。
  final int index;

  /// 点了某一项：回调它对应的分支序号。
  final ValueChanged<int> onDestination;
  final ConnectionPhase phase;
  final VoidCallback onPower;
  final bool hasSubscription;

  /// 连着、出站模式是直连，交给 [PowerButton]。
  final bool direct;

  static const _icons = <(IconData, IconData)>[
    (CsIcons.home, CsIconsFilled.home),
    (CsIcons.public, CsIconsFilled.public),
    (CsIcons.bookmark, CsIconsFilled.bookmark),
    (CsIcons.settings, CsIconsFilled.settings),
  ];

  /// 选中项除了名字以外占的宽度：左右内边距 25、图标 22、间距 6，再留 5。
  static const double _selectedChrome = 58;

  /// 四项各自对应主框架的哪个分支。主框架有五个分支（桌面的侧栏用得到第 3 个「附加规则」）；
  /// 手机上规则是进阶功能，从设置页进，不占底部栏。
  static const _branches = [0, 1, 2, 4];

  /// 分支序号对应底部栏的第几项。停在规则那个分支时（从别处带过来的状态）标出「设置」。
  static int _itemOf(int branch) {
    final i = _branches.indexOf(branch);
    return i >= 0 ? i : _branches.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final labels = [
      l10n.navHome,
      l10n.navProxies,
      l10n.navProfiles,
      l10n.navSettings,
    ];
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: tone.bar,
        shape: const StadiumBorder(),
        shadows: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 28,
            spreadRadius: -14,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            Expanded(
              // 没选中的几项最宽 48。栏窄的时候（用户把显示调大、分屏）它们让出地方，
              // 先保证选中项的名字完整，最窄到 40；各项之间的空隙也能点
              child: LayoutBuilder(
                builder: (context, box) {
                  // 选中项的名字实际有多宽（各语言不一样，系统字号也会变）
                  final label = TextPainter(
                    text: TextSpan(
                      text: labels[_itemOf(index)],
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  )..layout();
                  final labelWidth = label.width;
                  label.dispose();
                  // 没选中的几项都缩到最窄（40）以后，名字最多能有多宽（_selectedChrome 里多留的 5 不算）
                  final room = box.maxWidth - 40.0 * (_branches.length - 1) - (_selectedChrome - 5);
                  // 放得下：原样。差一点：整个名字缩小到正好放下（不低于 kMinFitScale，再留一点
                  // 余量给字距）。差得多（英文加大字号）：不写名字，只留图标——截了一半淡出的词
                  // 认不出来，读屏的名字不受影响（由 labelOf 给）
                  final fit = labelWidth <= room ? 1.0 : (room / labelWidth) * 0.98;
                  final showLabel = fit >= kMinFitScale;
                  final selectedRoom = showLabel ? _selectedChrome + labelWidth * fit : 48.0;
                  final each =
                      ((box.maxWidth - selectedRoom) / (_branches.length - 1))
                          .clamp(40.0, 48.0);
                  return SlideStrip(
                    count: _branches.length,
                    selected: _itemOf(index),
                    spaceBetween: true,
                    // 窄屏加长词（英文）时，选中项的名字收窄并淡出，图标都保留
                    shrinkSelected: true,
                    onSelect: (i) => onDestination(_branches[i]),
                    labelOf: (i) => labels[i],
                    itemBuilder: (context, i, selected) => ConstrainedBox(
                      // 可点的高度由 SlideStrip 保证到 48
                      constraints: BoxConstraints(
                        minWidth: each,
                        minHeight: 44,
                      ),
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: selected && showLabel ? 11 : 0,
                          right: selected && showLabel ? 14 : 0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // 线框渐变成实心（两个字体交叠淡入淡出）
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                AnimatedOpacity(
                                  opacity: selected ? 0 : 1,
                                  duration: Motion.fade,
                                  child: Icon(_icons[i].$1),
                                ),
                                AnimatedOpacity(
                                  opacity: selected ? 1 : 0,
                                  duration: Motion.fade,
                                  child: Icon(_icons[i].$2),
                                ),
                              ],
                            ),
                            if (selected && showLabel) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: _FadeIn(
                                  key: ValueKey('nav-label-$i'),
                                  // 汉字在行框里偏下（底边比基线低）：上提一点，
                                  // 看起来才和图标一起落在色块正中
                                  child: CjkLift(
                                    text: labels[i],
                                    fontSize: 14,
                                    child: Text(
                                      labels[i],
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.fade,
                                      // 放得下时不给 style：和原来一模一样
                                      style: fit == 1.0
                                          ? null
                                          : TextStyle(
                                              fontSize:
                                                  (Theme.of(context).textTheme.labelLarge?.fontSize ?? 14) * fit,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
            PowerButton(phase: phase, onTap: onPower, enabled: hasSubscription, direct: direct),
          ],
        ),
      ),
    );
  }
}

/// 新出现的文字淡入（底部导航选中项的名字）。
class _FadeIn extends StatelessWidget {
  const _FadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 290),
      curve: const Interval(0.3, 1, curve: Curves.easeOut),
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: child,
    );
  }
}

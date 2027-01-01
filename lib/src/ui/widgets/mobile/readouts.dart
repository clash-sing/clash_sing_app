import 'dart:math' as math;

import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:material_ui/material_ui.dart';

/// 订阅表里的到期时间（epoch 秒；兼容毫秒）转成日期。
///
/// 数值是订阅给的，可能是任何整数：超出 [DateTime] 能表示的范围时（例如按纳秒写的）当成没有到期时间。
DateTime? expiryDate(int? value) {
  if (value == null || value <= 0) return null;
  final ms = value > 100000000000 ? value : value * 1000;
  return ms > _maxDateMs ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

/// [DateTime] 能表示的最大毫秒数，再大就抛错。
const int _maxDateMs = 8640000000000000;

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 延迟：数字自己上色（快绿、中琥珀、慢红）；没测过写「--」；测速失败写「超时」。
///
/// 现有数据里测速失败只有一种（测过但延迟不大于 0），分不出超时和出错，统一写「超时」。
/// 正在测速：延迟数字先变淡，等新结果。固定亮 900ms（和测速图标摆一下的时间一样长），
/// 不跟着测速结束：整组测速时内核不告诉我们什么时候测完，逐个测速的结果陆续回来。
final ValueNotifier<bool> latencyTesting = ValueNotifier(false);
int _testingRun = 0;

/// 点了测速时调用：延迟数字变淡、测速图标摆一下。
void markLatencyTesting() {
  final run = ++_testingRun;
  latencyTesting.value = true;
  Future<void>.delayed(Motion.spin, () {
    if (run == _testingRun) latencyTesting.value = false;
  });
}

/// 测速图标：[latencyTesting] 亮起时左右摆一下。
class SweepIcon extends StatefulWidget {
  const SweepIcon({super.key, required this.icon, this.size = 22, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  State<SweepIcon> createState() => _SweepIconState();
}

class _SweepIconState extends State<SweepIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.spin);
  late final Animation<double> _turns = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -0.105), weight: 30),
    TweenSequenceItem(tween: Tween(begin: -0.105, end: 0.105), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 0.105, end: 0.0), weight: 30),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    latencyTesting.addListener(_onTesting);
  }

  void _onTesting() {
    if (latencyTesting.value && mounted && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    latencyTesting.removeListener(_onTesting);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turns,
    child: Icon(widget.icon, size: widget.size, color: widget.color),
  );
}

/// 延迟的三格信号：格数越多越快，和手机信号的读法一样。
///
/// 分档用的是 [LatencyText] 给数字上色的同一组界线，不另立标准：快三格，中两格，慢一格；
/// 超时和没测过的一格都不亮。它是颜色之外的第二种表示（分不清红绿的人也看得出来）。
/// 只是画：读屏读的是旁边的数字。
class LatencySignal extends StatelessWidget {
  const LatencySignal({super.key, required this.delay, required this.tested});

  final int delay;
  final bool tested;

  /// 画出来多宽：三格各 3，中间两道缝各 2。
  static const double width = 13;

  static int barsFor(int delay, {required bool tested}) => !tested || delay <= 0
      ? 0
      : delay < LatencyText.fastBelow
      ? 3
      : delay < LatencyText.mediumBelow
      ? 2
      : 1;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final bars = barsFor(delay, tested: tested);
    final color = bars == 3
        ? tone.fast
        : bars == 2
        ? tone.medium
        : tone.slow;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: 12,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (i, h) in const [5.0, 8.0, 12.0].indexed)
              Container(
                key: ValueKey(i < bars ? 'signal-on-$i' : 'signal-off-$i'),
                width: 3,
                height: h,
                decoration: BoxDecoration(
                  color: i < bars ? color : tone.track,
                  borderRadius: const BorderRadius.all(Radius.circular(1)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class LatencyText extends StatelessWidget {
  const LatencyText({
    super.key,
    required this.delay,
    required this.tested,
    this.size = 16,
    this.onSel = false,
    this.timeoutSize,
    this.unitSize = 10,
    this.dimWithColor = false,
  });

  final int delay;

  /// 这个节点有没有测过速。
  final bool tested;
  final double size;

  /// 「超时」两个字的字号。不指定时是数字字号的 0.8 倍。
  final double? timeoutSize;

  /// 是否压在「选中」的深蓝底上（换用亮一档的颜色）。
  final bool onSel;

  /// 「ms」的字号。
  final double unitSize;

  /// 测速时变淡的做法：false 时整段文字渐隐（一层透明度）；true 时直接把文字颜色调淡，不渐变。
  /// 一屏有很多个延迟数字、硬件又弱的时候用 true：每一层透明度都要单独合成。
  final bool dimWithColor;

  /// 分档的界线：低于 150 快，低于 400 中，其余慢。
  /// 旧组件用的 `LatencyColorUtil` 是 250 / 400。
  static const int fastBelow = 150;
  static const int mediumBelow = 400;

  @override
  Widget build(BuildContext context) {
    if (dimWithColor) {
      return ValueListenableBuilder<bool>(
        valueListenable: latencyTesting,
        builder: (context, testing, _) => _buildText(context, dim: testing),
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: latencyTesting,
      builder: (context, testing, child) =>
          AnimatedOpacity(
            opacity: testing ? 0.28 : 1,
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
            child: child,
          ),
      child: _buildText(context),
    );
  }

  Widget _buildText(BuildContext context, {bool dim = false}) {
    final tone = AppTone.of(context);
    // 和渐隐到的那一档一样淡
    Color faded(Color c) => dim ? c.withValues(alpha: c.a * 0.28) : c;
    if (!tested) {
      return Text('--', style: AppType.numerals(fontSize: size, color: faded(onSel ? tone.onSel.withValues(alpha: 0.78) : tone.mut)));
    }
    if (delay <= 0) {
      return Text(
        S.of(context).latencyTimeout,
        style: TextStyle(fontSize: timeoutSize ?? size * 0.8, fontWeight: FontWeight.w700, color: faded(onSel ? tone.slowOnSel : tone.slow)),
      );
    }
    final color = faded(delay < fastBelow
        ? (onSel ? tone.fastOnSel : tone.fast)
        : delay < mediumBelow
        ? (onSel ? tone.mediumOnSel : tone.medium)
        : (onSel ? tone.slowOnSel : tone.slow));
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$delay', style: AppType.numerals(fontSize: size, color: color)),
          TextSpan(
            text: ' ms',
            style: TextStyle(fontSize: unitSize, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// `assets/fonts/CsDisplayCjk.ttf` 里有的汉字：大字位置上那四个词（长期、不限、已到期、
/// 今天，含繁体）用到的字。改了这四个词的文案，要重新裁剪字体并更新这里（有测试守着）。
const String kDisplayCjkGlyphs = '长期不限已到今天長';

/// 标志在几行字的第一行旁边、和这一行上下居中时，它上面留多少。[lineHeight] 是字号 1 倍时一行的高。
double firstLineIconInset(BuildContext context, {required double lineHeight, required double icon}) =>
    math.max(0, (MediaQuery.textScalerOf(context).scale(lineHeight) - icon) / 2);

/// 订阅的更新状态，直接写在页面上的读数：更新中转圈，失败写红字「更新失败：原因」
/// （原因不明时只写「更新失败」），成功时不显示。
///
/// 给它的宽度放不下整句时（英文、字号调大）只写原因：前面的图标已经表示失败，
/// 被截掉的不能是原因——这一行的用处就是告诉人为什么失败。要写全的那几类（[syncFailureWraps]）不缩短，换行。
class SyncNote extends StatelessWidget {
  const SyncNote({
    super.key,
    required this.status,
    this.failure,
    this.nodes = const [],
    this.color,
    this.badColor,
    this.fontSize = 11,
  });

  final SyncStatus? status;

  /// 失败的原因类别：有的话写成「更新失败：超时」。
  final SyncFailure? failure;

  /// 原因里写的名字（[syncFailureLabel] 的 `nodes`），不传时写不带名字的一句。
  final List<String> nodes;
  final Color? color;
  final Color? badColor;

  /// 字号；前面的图标（更新中的圈）比它大 3。电视上隔得远，传电视的字号。
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final iconSize = fontSize + 3;
    return switch (status) {
      SyncStatus.loading => SizedBox.square(
        dimension: iconSize,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: color ?? tone.mut,
          // 读状态，不读动作名（「更新订阅」听起来像一颗按钮）
          semanticsLabel: S.of(context).a11ySyncing,
        ),
      ),
      // 失败是状态变化：读屏要播报
      SyncStatus.error => Semantics(
        liveRegion: true,
        child: LayoutBuilder(
          builder: (context, box) {
            final l10n = S.of(context);
            final style = TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: badColor ?? tone.bad);
            var text = syncFailedText(l10n, failure, nodes: nodes);
            final reason = failure;
            final wraps = syncFailureWraps(failure);
            if (reason != null && reason != SyncFailure.other && !wraps && box.hasBoundedWidth) {
              final painter = TextPainter(
                text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              // 减去图标和缝 3
              if (painter.width > box.maxWidth - iconSize - 3) text = syncFailureLabel(l10n, reason);
              painter.dispose();
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              // 有几行时图标在第一行旁边
              crossAxisAlignment: wraps ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.only(
                    top: wraps
                        ? firstLineIconInset(
                            context,
                            lineHeight: fontSize * (DefaultTextStyle.of(context).style.height ?? 1.2),
                            icon: iconSize,
                          )
                        : 0,
                  ),
                  child: Icon(CsIcons.syncProblem, size: iconSize, color: badColor ?? tone.bad),
                ),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    text,
                    maxLines: wraps ? null : 1,
                    overflow: wraps ? null : TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// 节点名：按「|」拆成主行和副行。主行最多一行（没有副行时最多两行），放不下末尾截断。
class NodeLabel extends StatelessWidget {
  const NodeLabel({
    super.key,
    required this.name,
    this.secondary,
    this.color,
    this.mutedColor,
    this.fontSize = 14,
    this.secondaryFontSize = 11,
    this.weight = FontWeight.w700,
  });

  final String name;

  /// 指定副行的文字（不指定时用节点名里「|」后面的部分）。
  final String? secondary;
  final Color? color;
  final Color? mutedColor;

  final double fontSize;

  /// 副行的字号。电视上隔得远，传电视的字号。
  final double secondaryFontSize;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final n = splitNodeName(name);
    final second = secondary ?? n.secondary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n.primary,
          maxLines: second == null ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: fontSize, fontWeight: weight, color: color ?? tone.ink, height: 1.3),
        ),
        if (second != null)
          Text(
            second,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // 字重写明：外面（例如能滑动选中的一组）给的默认字重可能是粗的
            style: TextStyle(fontSize: secondaryFontSize, fontWeight: FontWeight.w400, color: mutedColor ?? tone.mut, height: 1.35),
          ),
      ],
    );
  }
}

/// 订阅的两格读数：左边流量，右边到期。不是每个订阅都按时计费，所以两格各有几种写法。
class SubscriptionReadout extends StatelessWidget {
  const SubscriptionReadout({
    super.key,
    required this.summary,
    this.small = false,
    this.color,
    this.mutedColor,
    this.alarmColor,
    this.scale = 1,
  });

  /// null 表示订阅没有提供流量和到期信息。
  final SubscriptionSummary? summary;

  /// 订阅页列表里用小一号的字。
  final bool small;
  final Color? color;
  final Color? mutedColor;
  final Color? alarmColor;

  /// 所有字号和间距一起乘的倍数（隔着几米看的大屏上用大一号的，见 `TvStyle.readoutScale`）。
  final double scale;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final ink = color ?? tone.ink;
    final mut = mutedColor ?? tone.mut;
    final bad = alarmColor ?? tone.bad;
    final s = summary;
    if (s == null) {
      return Padding(
        padding: EdgeInsets.only(top: 6 * scale),
        child: Text(l10n.noUsageInfo, style: TextStyle(fontSize: 11 * scale, color: mut)),
      );
    }
    final date = s.expireAt == null ? '' : _ymd(s.expireAt!);
    final Widget left = switch (s.traffic) {
      TrafficKind.remaining => _cell(context, s.trafficNumber, s.trafficUnit, l10n.remainingOf(s.totalText), s.trafficAlarm ? bad : ink, mut, false),
      TrafficKind.exhausted => _cell(context, '0', 'GB', l10n.allDataUsed(s.totalText), bad, mut, false),
      TrafficKind.unlimited => _cell(context, l10n.unlimitedData, '', l10n.noDataCap, ink, mut, true),
    };
    final Widget right = switch (s.expiry) {
      ExpiryKind.days => _cell(context, '${s.days}', l10n.daysUnit(s.days), l10n.expiresOn(date), s.expiryAlarm ? bad : ink, mut, false),
      ExpiryKind.today => _cell(context, l10n.todayWord, '', l10n.expiresToday, bad, mut, true),
      ExpiryKind.expired => _cell(context, l10n.expiredWord, '', l10n.expiresOn(date), bad, mut, true),
      ExpiryKind.never => _cell(context, l10n.neverExpires, '', l10n.noExpiryDate, ink, mut, true),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 5, child: left),
        SizedBox(width: 12 * scale),
        Expanded(flex: 4, child: right),
      ],
    );
  }

  Widget _cell(BuildContext context, String big, String unit, String caption, Color color, Color mut, bool word) {
    final numSize = (small ? 30.0 : 44.0) * scale;
    // 单位是小字，跟着系统字号放大（大数字本来就大，不跟）；封顶 1.3 倍，不和数字抢
    final unitSize = MediaQuery.textScalerOf(context).scale(13 * scale).clamp(13 * scale, 13 * scale * 1.3);
    // 大数位置上的词（长期、不限、已到期）：粗体、放宽字距，和旁边的数字落在同一条基线上。
    // 汉字的字面高度要和数字的高度相当（数字高约 0.72 个字号，汉字高约 0.82 个字号），
    // 所以汉字的字号比数字小一档；拉丁字母用特粗。放不下时整个词缩小，不折行。
    final cjk = CjkLift.hasCjk(big);
    final wordSize = (cjk ? (small ? 25.0 : 36.0) : (small ? 21.0 : 28.0)) * scale;
    final style = word
        ? TextStyle(
            fontSize: wordSize,
            height: 1,
            color: color,
            // 回退表里的中文字体最粗只到粗体，笔画比旁边特粗的数字细一档。这几个词用随包带的
            // 字形（和数字同一档字重；只含 kDisplayCjkGlyphs 里的字；别的字落到回退表里的中文字体）
            fontFamily: cjk ? 'CsDisplayCjk' : null,
            fontWeight: FontWeight.w800,
            letterSpacing: cjk ? wordSize * 0.06 : -0.3,
          )
        : AppType.numerals(fontSize: numSize, color: color, height: 1, tabular: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: numSize + 2 * scale,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  // 词的那一格里放一个看不见、不占宽度的数字，让词和旁边那一格的数字用同一条基线。
                  // 否则两格只是底边对齐，字号不同，基线就不在一条线上
                  if (word)
                    SizedBox(
                      width: 0,
                      child: Text(
                        '0',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        textScaler: TextScaler.noScaling,
                        style: AppType.numerals(fontSize: numSize, color: const Color(0x00000000), height: 1),
                      ),
                    ),
                  // 汉字的底边比基线低一点：上提约 0.09 个字高，底边才和数字的底边齐
                  Transform.translate(
                    offset: Offset(0, word && cjk ? -CjkLift.baselineRatio * wordSize : 0),
                    child: Text(big, maxLines: 1, textScaler: TextScaler.noScaling, style: style),
                  ),
                  if (unit.isNotEmpty) ...[
                    SizedBox(width: 4 * scale),
                    // 「天」这样的汉字单位和「长期」一样上提（汉字底边比基线低）；GB 不动
                    Transform.translate(
                      offset: Offset(0, CjkLift.hasCjk(unit) ? -CjkLift.baselineRatio * unitSize : 0),
                      child: Text(
                        unit,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(fontSize: unitSize, fontWeight: FontWeight.w700, color: color),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 4 * scale),
        // 默认字号下一行。系统字号放到 1.3 倍起可以折成两行：到期日期不能被截成「2027-03-…」
        // （英文「Expires 2027-03-01」在 1.3 倍下一行已经放不下。1.29 是给浮点留的余量）
        Text(
          caption,
          maxLines: MediaQuery.textScalerOf(context).scale(1) >= 1.29 ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11 * scale, color: mut),
        ),
      ],
    );
  }
}

/// 延迟读给读屏的说法：「未测速」「超时」「延迟 87 毫秒」。画面上写的是「--」和「87 ms」。
String spokenLatency(S l10n, {required int delay, required bool tested}) =>
    !tested ? l10n.a11yNotTested : (delay <= 0 ? l10n.latencyTimeout : l10n.a11yLatencyMs('$delay'));

/// 节点名读给读屏的说法：名字里的「|」是分隔符，读成停顿。
String spokenNodeName(String name, [String separator = '，']) =>
    displayNodeName(name).split('|').map((part) => part.trim()).where((part) => part.isNotEmpty).join(separator);

/// 代理组的名字和里面有几个节点：「proxy · 10 个节点」。嵌套的代理组不算（订阅页、节点页写的
/// 也是节点数）；里面全是代理组时写一共几项。[name] 给空就只有后面那一段：名字很长时
/// 截断的是名字，后面这段留着。
String groupNameWithCount(S l10n, String name, {required int nodes, required int total}) =>
    nodes == 0 ? l10n.proxyGroupNamed(name, total) : '$name · ${l10n.nodeTotal('$nodes')}';

/// 订阅那一块读给读屏的一句话。画面上是分开的几段大小字，照着读是
/// 「87.3，GB，剩余流量，共 100 GB，103，天…」，数字和它的意思对不上。
String subscriptionSpoken(
  S l10n, {
  required String name,
  bool current = false,
  SyncStatus? sync,
  SyncFailure? failure,
  List<String> failureNodes = const [],
  required SubscriptionSummary? summary,
  String? tail,
}) {
  final s = summary;
  final date = s?.expireAt == null ? '' : _ymd(s!.expireAt!);
  return [
    name,
    if (current) l10n.activeTag,
    if (sync == SyncStatus.loading) l10n.a11ySyncing,
    if (sync == SyncStatus.error) syncFailedText(l10n, failure, nodes: failureNodes),
    if (s == null)
      l10n.noUsageInfo
    else ...[
      switch (s.traffic) {
        TrafficKind.remaining => l10n.a11yTrafficRemaining('${s.trafficNumber} ${s.trafficUnit}', s.totalText),
        TrafficKind.exhausted => l10n.allDataUsed(s.totalText),
        TrafficKind.unlimited => l10n.noDataCap,
      },
      switch (s.expiry) {
        ExpiryKind.days => l10n.a11yExpiresInDays('${s.days}', date),
        ExpiryKind.today => l10n.expiresToday,
        ExpiryKind.expired => '${l10n.expiredWord}${l10n.a11ySeparator}${l10n.expiresOn(date)}',
        ExpiryKind.never => l10n.noExpiryDate,
      },
    ],
    ?tail,
  ].join(l10n.a11ySeparator);
}

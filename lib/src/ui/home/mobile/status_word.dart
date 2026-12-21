import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 连接状态：一个圆点加一个词（未连接、连接中、已连接……）。
///
/// 各个词宽度不一样。换词时新旧两个词都靠右叠着淡入淡出，整块的宽度平着变过去，
/// 圆点跟着平移——不会先错开半个字、等旧词撤掉再跳回来。
///
/// [atStart] 给靠起始边排的地方用（桌面侧栏）：圆点和词的起点都不动，旧词淡完新词才出现；
/// 放不下时不缩小，按词折成两行，两行还写不全的用省略号，鼠标停上去看全文。圆点对着第一行。
class StatusWord extends StatelessWidget {
  const StatusWord({super.key, required this.word, required this.failed, this.maxWidth, this.atStart = false});

  final String word;

  /// 最宽这么多：超出就整体缩小（屏很窄、字号调得很大、英文的长词同时出现时），
  /// 不把页头那一行撑破；[atStart] 时不缩小，折行。不给就不限。
  final double? maxWidth;

  /// 连接失败：圆点是红的。
  final bool failed;

  /// 靠起始边排（见类的说明）；默认靠右。
  final bool atStart;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final max = maxWidth;
    final align = atStart ? AlignmentDirectional.centerStart : Alignment.centerRight;
    final Curve fade = atStart ? const Interval(0.5, 1) : Curves.linear;
    // 16 号粗体：主页第一眼要回答的是连没连上，这个词不能比流量读数下面的小字还小。
    // 汉字在行框里偏下，上提一点，和左边的圆点对齐
    final label = CjkLift(
      key: ValueKey(word),
      text: word,
      fontSize: 16,
      child: Text(
        word,
        maxLines: atStart ? 2 : null,
        overflow: atStart ? TextOverflow.ellipsis : null,
        style: _style.copyWith(color: tone.ink),
      ),
    );
    final moving = AnimatedSize(
      duration: Motion.fade,
      curve: Motion.slide,
      alignment: align,
      child: AnimatedSwitcher(
        duration: Motion.fade,
        // 退场的那一份是倒着走的：两边都用后半段，正好一个走完另一个才开始
        switchInCurve: fade,
        switchOutCurve: fade,
        layoutBuilder: (current, previous) => Stack(alignment: align, children: [...previous, ?current]),
        child: label,
      ),
    );
    // 渐变的只是「红的程度」；圆点本来的颜色每一帧取当时的主题，
    // 连接 / 断开时和整套配色一起到位
    final dot = TweenAnimationBuilder<double>(
      tween: Tween(end: failed ? 1 : 0),
      duration: still ? Duration.zero : Motion.tone,
      builder: (context, t, _) => DecoratedBox(
        key: const ValueKey('status-dot'),
        decoration: BoxDecoration(shape: BoxShape.circle, color: Color.lerp(tone.dot, tone.bad, t)),
        child: const SizedBox(width: _dotSize, height: _dotSize),
      ),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: atStart ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        // 折成两行时圆点对着第一行：放进一个一行高的格子里居中
        if (atStart)
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(_style.fontSize!) * _style.height!,
            child: Center(widthFactor: 1, child: dot),
          )
        else
          dot,
        const SizedBox(width: _gap),
        // 关了动画就不套：时长是 0 的 AnimatedSize 在排版途中改自己的大小，会报错
        if (atStart) Flexible(child: still ? label : moving) else if (still) label else moving,
      ],
    );
    if (max == null) return row;
    if (atStart) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: max),
        child: FullTextTip(message: word, child: row),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: FittedBox(fit: BoxFit.scaleDown, alignment: align, child: row),
    );
  }

  static const TextStyle _style = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700);
  static const double _dotSize = 9;
  static const double _gap = 7;

  /// [word] 排成一行要多宽（连同圆点）：桌面侧栏拿它判断状态词放不放得下开关旁边。
  static double singleLineWidth(BuildContext context, String word) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: DefaultTextStyle.of(context).style.merge(_style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return _dotSize + _gap + width;
  }
}

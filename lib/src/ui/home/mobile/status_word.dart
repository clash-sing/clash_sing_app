import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 主页页头靠右的状态：一个圆点加一个词（未连接、连接中、已连接……）。
///
/// 各个词宽度不一样。换词时新旧两个词都靠右叠着淡入淡出，整块的宽度平着变过去，
/// 圆点跟着平移——不会先错开半个字、等旧词撤掉再跳回来。
class StatusWord extends StatelessWidget {
  const StatusWord({super.key, required this.word, required this.failed, this.maxWidth});

  final String word;

  /// 最宽这么多：超出就整体缩小（屏很窄、字号调得很大、英文的长词同时出现时），
  /// 不把页头那一行撑破。不给就不限。
  final double? maxWidth;

  /// 连接失败：圆点是红的。
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final max = maxWidth;
    // 16 号粗体：主页第一眼要回答的是连没连上，这个词不能比流量读数下面的小字还小。
    // 汉字在行框里偏下，上提一点，和左边的圆点对齐
    final label = CjkLift(
      key: ValueKey(word),
      text: word,
      fontSize: 16,
      child: Text(
        word,
        style: TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: tone.ink),
      ),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 渐变的只是「红的程度」；圆点本来的颜色每一帧取当时的主题，
        // 连接 / 断开时和整套配色一起到位
        TweenAnimationBuilder<double>(
          tween: Tween(end: failed ? 1 : 0),
          duration: still ? Duration.zero : Motion.tone,
          builder: (context, t, _) => DecoratedBox(
            key: const ValueKey('status-dot'),
            decoration: BoxDecoration(shape: BoxShape.circle, color: Color.lerp(tone.dot, tone.bad, t)),
            child: const SizedBox(width: 9, height: 9),
          ),
        ),
        const SizedBox(width: 7),
        // 关了动画就不套：时长是 0 的 AnimatedSize 在排版途中改自己的大小，会报错
        if (still)
          label
        else
          AnimatedSize(
            duration: Motion.fade,
            curve: Motion.slide,
            alignment: Alignment.centerRight,
            child: AnimatedSwitcher(
              duration: Motion.fade,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
              child: label,
            ),
          ),
      ],
    );
    if (max == null) return row;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: row),
    );
  }
}

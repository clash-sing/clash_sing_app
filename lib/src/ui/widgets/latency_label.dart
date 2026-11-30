import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/utils/latency_color_util.dart';
import 'package:material_ui/material_ui.dart';

/// 节点延迟文字：首页节点卡与节点页共用，保证两处显示一致。
///
/// - 没有测速结果（[urlTestTime] 为 0：没测过，或上次测速失败）显示「--」；
/// - 有结果时显示毫秒数，前面带一个按档位着色的圆点，档位与 [LatencyColorUtil]
///   一致。数字保持正文颜色，圆点只作辅助，不单靠颜色区分。
class LatencyLabel extends StatelessWidget {
  const LatencyLabel({
    super.key,
    required this.urlTestTime,
    required this.urlTestDelay,
    this.style,
  });

  /// 上次测速的时间戳，0 表示没有结果。
  final int urlTestTime;

  /// 上次测速的延迟（毫秒）。
  final int urlTestDelay;

  final TextStyle? style;

  @visibleForTesting
  static const dotKey = ValueKey('latency_label_dot');

  static const double _dotSize = 6.0;

  bool get _hasResult => urlTestTime != 0;

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? Theme.of(context).textTheme.bodySmall;
    if (!_hasResult) {
      return Text(' -- ', style: textStyle);
    }
    final appColors = Theme.of(context).extension<AppColors>()!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          key: dotKey,
          decoration: BoxDecoration(
            color: LatencyColorUtil.getColor(urlTestDelay, appColors),
            shape: BoxShape.circle,
          ),
          child: const SizedBox(width: _dotSize, height: _dotSize),
        ),
        const SizedBox(width: 4.0),
        Text('${urlTestDelay}ms', style: textStyle),
      ],
    );
  }
}

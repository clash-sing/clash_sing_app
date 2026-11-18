import 'package:material_ui/material_ui.dart';

/// 节点延迟文字：首页节点卡与节点页共用，保证两处显示一致。
///
/// 没有测速结果（[urlTestTime] 为 0：没测过，或上次测速失败）显示「--」；
/// 有结果时显示毫秒数。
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

  @override
  Widget build(BuildContext context) {
    return Text(
      urlTestTime == 0 ? ' -- ' : '${urlTestDelay}ms',
      style: style ?? Theme.of(context).textTheme.bodySmall,
    );
  }
}

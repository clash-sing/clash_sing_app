import 'package:material_ui/material_ui.dart';

/// 内容的高度在变（一块在展开或收起）时，由 [pixelsFor] 决定这一帧页面滚到哪里。
///
/// 在排版的同一帧里生效：页面和内容一起动，不会慢一帧。[pixelsFor] 返回 null 时
/// 和系统默认一样。手指正在拖的时候不干预。滚到头以后怎么样也跟着平台：Mac 上会回弹。
class FollowContentPhysics extends ScrollPhysics {
  const FollowContentPhysics({super.parent, required this.pixelsFor});

  /// 参数是这一帧能滚到的最远位置。
  final double? Function(double maxScrollExtent) pixelsFor;

  @override
  FollowContentPhysics applyTo(ScrollPhysics? ancestor) =>
      FollowContentPhysics(parent: buildParent(ancestor), pixelsFor: pixelsFor);

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling) {
      final wanted = pixelsFor(newPosition.maxScrollExtent);
      if (wanted != null) return wanted.clamp(newPosition.minScrollExtent, newPosition.maxScrollExtent);
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

/// 页面里有一块在原地展开 / 收起、而且展开后内容比屏幕高时，页面该滚到哪里。
///
/// 配合 [FollowContentPhysics]：页面和展开区按同一个进度一起动，是一个连贯的动作。
/// 记下三个量：收起时页面离底多远、展开到头时离底多远（通常是 0，贴底）、收起时页面
/// 底下空着多高（内容比屏幕矮的那一截，开合期间要用一段等高的空白垫上）。
class ExpandFollow {
  double closedGap = 0;
  double openGap = 0;
  double slack = 0;

  /// 开合进行中（含走完的那一帧）。
  bool active = false;

  /// 开始展开或收起。[gapFromEnd] 是此刻页面离底的距离，[measureSlack] 量此刻底下空着多高。
  ///
  /// 已经在开合中（半路上又点了一次）时什么都不重新量：沿原来的路线折回去。半路上量到的
  /// 都是中间状态，拿它当端点，页面会跳一下。
  void start({required bool opening, required double gapFromEnd, required double Function() measureSlack}) {
    if (!active) {
      if (opening) {
        closedGap = gapFromEnd;
        openGap = 0;
        slack = measureSlack();
      } else {
        openGap = gapFromEnd;
      }
    }
    active = true;
  }

  void finish() => active = false;

  /// 进度是 [t]（0 收起，1 展开）时页面的位置。
  double pixelsFor(double maxScrollExtent, double t) => maxScrollExtent - (closedGap + (openGap - closedGap) * t);

  /// 进度是 [t] 时垫在最底下的空白有多高。
  double padFor(double t) => active ? slack * (1 - t) : 0;
}

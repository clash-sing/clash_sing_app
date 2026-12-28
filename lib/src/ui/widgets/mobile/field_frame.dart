import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/pixel_border.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框的焦点框：里面的输入框获得焦点时，整块一圈 2 宽的深蓝框；出错时是红框
/// （没聚焦也在）。没聚焦、没出错时，触控的平台没有任何线；鼠标操作的平台有一圈 1 宽的灰线：
/// 那里输入框的底色和它所在的面只差一点。
///
/// 为什么不用 `InputDecoration` 自己的边框：
/// - 底线（`UnderlineInputBorder`）只加深下边一条，两头还会沿着圆角翘起来，不像是这一块
///   自己的状态；
/// - 外框（`OutlineInputBorder`）配上常驻在上面的标签，会把标签顶到边框上、在边框上开缺口，
///   标签的位置跟着变。
/// 所以框画在输入框的上面一层：不占位，输入框的大小和标签的位置都不变，也不挡点击。
/// 输入框自己的各种边框都不画线（要保留圆角的话给一个不画线的边框）。
///
/// [radius] 是这一块自己的圆角（按它在一组拼块里的位置）。
class FieldFrame extends StatefulWidget {
  const FieldFrame({super.key, required this.radius, this.error = false, required this.child});

  final BorderRadius radius;
  final bool error;
  final Widget child;

  @override
  State<FieldFrame> createState() => _FieldFrameState();
}

class _FieldFrameState extends State<FieldFrame> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Focus(
      // 只用来知道里面有没有焦点：自己不接焦点，也不在 Tab 的顺序里
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: Stack(
        children: [
          widget.child,
          // 两圈各自淡入淡出：聚焦时出错、改对，是一圈换成另一圈，不是一帧里换颜色
          if (isDesktopPlatform)
            _ring('field-line', DesktopLook.fieldLine(tone), width: 1, shown: !_focused && !widget.error),
          _ring('field-frame', tone.sel, shown: _focused && !widget.error),
          _ring('field-frame-error', tone.bad, shown: widget.error),
        ],
      ),
    );
  }

  Widget _ring(String key, Color color, {double width = 2, required bool shown}) {
    final decoration = BoxDecoration(
      borderRadius: widget.radius,
      border: Border.all(color: color, width: width),
    );
    return Positioned.fill(
    child: IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.press,
        // 颜色直接取色调，不做渐变（不追着色调跑）
        // 鼠标操作的平台屏幕的缩放低，线落在半个像素上看得出来
        child: isDesktopPlatform
            ? PixelBorder(key: ValueKey(key), decoration: decoration)
            : DecoratedBox(key: ValueKey(key), decoration: decoration),
      ),
    ),
    );
  }
}

/// 鼠标操作的平台上输入框里的占位字，给 [InputDecoration.hint]（不用 hintText）。
///
/// 汉字的墨迹在行框里偏下，在一行高的框里看得出来：挪到正中（见 [CjkLift]）。拉丁字母和填好的字不动。
class FieldHint extends StatelessWidget {
  const FieldHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = DesktopLook.fieldHint(AppTone.of(context));
    return CjkLift(
      text: text,
      fontSize: style.fontSize!,
      child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
    );
  }
}

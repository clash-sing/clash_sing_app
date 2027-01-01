import 'package:material_ui/material_ui.dart';

/// 「还剩几天」是按画的那一刻算的：App 在后台过了零点，回到前台时日期变了就重画一次。
///
/// 触控的平台和电视用它，不定时去看日期。鼠标操作的平台常驻在前台，自己每分钟看一次。
class NewDayBuilder extends StatefulWidget {
  const NewDayBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  /// 现在几点。测试里换掉。
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  @override
  State<NewDayBuilder> createState() => _NewDayBuilderState();
}

class _NewDayBuilderState extends State<NewDayBuilder> {
  late final AppLifecycleListener _lifecycle;
  int _day = NewDayBuilder.clock().day;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: () {
        final day = NewDayBuilder.clock().day;
        if (day != _day) setState(() => _day = day);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, NewDayBuilder.clock());
}

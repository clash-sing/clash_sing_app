import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/utils/latency_color_util.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widget_previews.dart';

class LatencyIcon extends StatelessWidget {
  const LatencyIcon({required this.latency, this.size = 24, double? padding, super.key})
    : assert(size >= 0),
      assert(padding == null || padding >= 0),
      padding = padding ?? size / 8;
  final int? latency;
  final double size;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final appColors = Theme.of(context).extension<AppColors>()!;
    if (latency == null || latency! <= 0) {
      return _buildUnknown(context, [
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(latency, appColors),
      ]);
    } else if (latency! < 250) {
      return _buildUnknown(context, [
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(latency, appColors),
      ]);
    } else if (latency! < 400) {
      return _buildUnknown(context, [
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(0, appColors),
      ]);
    } else {
      return _buildUnknown(context, [
        LatencyColorUtil.getColor(latency, appColors),
        LatencyColorUtil.getColor(0, appColors),
        LatencyColorUtil.getColor(0, appColors),
      ]);
    }
  }

  Widget _buildUnknown(BuildContext context, List<Color> colors) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Expanded(flex: 2, child: Container()),
                Expanded(flex: 1, child: Container(color: colors[0])),
              ],
            ),
          ),
          Expanded(child: Container()),
          Expanded(
            child: Column(
              children: [
                Expanded(flex: 1, child: Container()),
                Expanded(flex: 2, child: Container(color: colors[1])),
              ],
            ),
          ),
          Expanded(child: Container()),
          Expanded(
            child: Column(
              children: [Expanded(child: Container(color: colors[2]))],
            ),
          ),
        ],
      ),
    );
  }
}

// @Preview(name: 'My Sample Text')
// Widget mySampleText() {
//   return const Text('Hello, World!');
// }

@Preview(name: 'Preview LatencyIcon')
Widget buttonPreview() {
  return Theme(
    data: ThemeData().copyWith(
      extensions: [
        AppColors(
          latencyLow: Colors.green,
          latencyMedium: Colors.orange,
          latencyHigh: Colors.red,
          latencyError: Colors.redAccent,
          latencyUnknown: Colors.grey,
          logDebug: Colors.grey,
          logInfo: Colors.blue,
          logWarn: Colors.orange,
          logError: Colors.red,
          downloadSpeed: Colors.blue,
          uploadSpeed: Colors.green,
          connected: Colors.green,
        ),
      ],
    ),
    child: const LatencyIcon(latency: 800),
  );
}

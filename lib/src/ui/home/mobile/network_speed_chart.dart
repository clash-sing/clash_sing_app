// import 'package:clash_sing_app/generated/app_localizations.dart';
// import 'package:clash_sing_app/src/theme/app_colors.dart';
// import 'package:clash_sing_app/src/utils/bytes_format.dart';
// import 'package:fl_chart/fl_chart.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

// TODO(迁移): 网速图当前被临时屏蔽（未在页面挂载），待恢复时接入
// VpnBloc.state.clientStatus（数据源与 fff_vpn 的 VpnState.traffic 一致）。
class NetworkSpeedChart extends StatelessWidget {
  const NetworkSpeedChart({super.key});

  @override
  Widget build(BuildContext context) {
    // final appColors = Theme.of(context).extension<AppColors>()!;
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );
    if (proxyState is! ProxyStarted) {
      return const SizedBox.shrink();
    }
    // 读取 clientStatus 仅为保持与 VpnBloc 订阅一致；图表恢复时在此累积数据点
    context.select<VpnBloc, ClientStatus?>((bloc) => bloc.state.clientStatus);
    return const SizedBox.shrink();
  }
}

  // Widget _buildLineChart(List<SpeedData> data, AppColors appColors) {
  //   final List<FlSpot> upSpots = data.map((entry) {
  //     return FlSpot(entry.time.millisecondsSinceEpoch.toDouble(), entry.up);
  //   }).toList();

  //   final List<FlSpot> downSpots = data.map((entry) {
  //     return FlSpot(entry.time.millisecondsSinceEpoch.toDouble(), entry.down);
  //   }).toList();

  //   return AspectRatio(
  //     aspectRatio: 2,
  //     child: Stack(
  //       children: [
  //         LineChart(
  //           duration: Duration.zero,
  //           LineChartData(
  //             lineTouchData: LineTouchData(enabled: false),
  //             gridData: FlGridData(show: true),
  //             borderData: FlBorderData(show: true),
  //             minX: downSpots.first.x,
  //             maxX: downSpots.last.x,
  //             minY: 0,
  //             titlesData: FlTitlesData(
  //               topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  //               rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
  //               bottomTitles: AxisTitles(
  //                 sideTitles: SideTitles(
  //                   showTitles: true,
  //                   getTitlesWidget: (value, meta) {
  //                     DateTime time = DateTime.fromMillisecondsSinceEpoch(value.toInt());
  //                     return Text(_formatTime(time), style: TextStyle(fontSize: 10));
  //                     // final index = value.toInt();
  //                     // if (index < data.length) {
  //                     //   return Text(_formatTime(data[index].time), style: TextStyle(fontSize: 10));
  //                     // }
  //                     // return const Text('');
  //                   },
  //                 ),
  //               ),
  //               leftTitles: AxisTitles(
  //                 sideTitles: SideTitles(
  //                   showTitles: true,
  //                   getTitlesWidget: (value, meta) {
  //                     return Text(
  //                       BytesFormat.format(value.toInt(), decimals: 0),
  //                       maxLines: 1,
  //                       overflow: TextOverflow.ellipsis,
  //                       style: TextStyle(fontSize: 8),
  //                     );
  //                   },
  //                   minIncluded: false,
  //                   maxIncluded: false,
  //                   reservedSize: 30,
  //                 ),
  //               ),
  //             ),
  //             lineBarsData: [
  //               // 上传流量线
  //               LineChartBarData(
  //                 spots: upSpots,
  //                 dotData: const FlDotData(show: false),
  //                 isCurved: false,
  //                 color: appColors.uploadSpeed,
  //                 barWidth: 2,
  //               ),
  //               // 下载流量线
  //               LineChartBarData(
  //                 spots: downSpots,
  //                 dotData: const FlDotData(show: false),
  //                 isCurved: false,
  //                 color: appColors.downloadSpeed,
  //                 barWidth: 2,
  //               ),
  //             ],
  //           ),
  //         ),
  //         Align(
  //           alignment: Alignment.topRight,
  //           child: Container(
  //             margin: const EdgeInsets.only(right: 8, top: 4),
  //             color: Theme.of(context).scaffoldBackgroundColor.withAlpha(128),
  //             child: Row(
  //               mainAxisSize: MainAxisSize.min,
  //               children: [
  //                 Text(
  //                   S.of(context).upload,
  //                   style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: appColors.uploadSpeed),
  //                 ),
  //                 SizedBox(width: 4,),
  //                 Text(
  //                   S.of(context).download,
  //                   style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: appColors.downloadSpeed),
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }

class SpeedData {
  final DateTime time;
  final double up;
  final double down;
  SpeedData(this.time, this.up, this.down);
}

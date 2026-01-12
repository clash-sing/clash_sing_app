import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class NetworkTrafficChart extends ConsumerStatefulWidget {
  const NetworkTrafficChart({super.key});

  @override
  ConsumerState<NetworkTrafficChart> createState() => _NetworkTrafficChartState();
}

class _NetworkTrafficChartState extends ConsumerState<NetworkTrafficChart> {
  final int displayedPoints = 300; // 只显示最后300个数据点
  final List<TrafficData> _trafficData = [];

  @override
  void initState() {
    super.initState();
  }

  String _formatTime(DateTime time) {
    return '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Theme.of(context).extension<AppColors>()!;
    final asyncProxyState = ref.watch(proxyStateStreamProvider);
    if (asyncProxyState.value != ProxyState.started) {
      _trafficData.clear();
      return const SizedBox.shrink();
    } else {
      final asyncStatus = ref.watch(connectedStreamProvider);
      if (asyncStatus.value != null) {
        _trafficData.add(TrafficData(
            DateTime.now(),
            asyncStatus.value!.uplink.toDouble(),
            asyncStatus.value!.downlink.toDouble()
        ));
        if (_trafficData.length > displayedPoints) {
          _trafficData.removeRange(0, _trafficData.length - displayedPoints);
        }
        return _buildLineChart(_trafficData, appColors);
      }
      return const SizedBox.shrink();
    }
  }


  Widget _buildLineChart(List<TrafficData> data, AppColors appColors) {
    final List<FlSpot> upSpots = data.map((entry) {
      return FlSpot(entry.time.millisecondsSinceEpoch.toDouble(), entry.up);
    }).toList();

    final List<FlSpot> downSpots = data.map((entry) {
      return FlSpot(entry.time.millisecondsSinceEpoch.toDouble(), entry.down);
    }).toList();

    debugPrint('downSpots.first.x: ${downSpots.first.x}');
    return AspectRatio(
      aspectRatio: 2,
      child: LineChart(
        duration: Duration.zero,
        LineChartData(
          lineTouchData: LineTouchData(enabled: false),
          gridData: FlGridData(show: true),
          minX: downSpots.first.x,
          maxX: downSpots.last.x,
          minY: 0,
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(
                showTitles: false,
              ),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(
                showTitles: false,
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  DateTime time = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                  return Text(_formatTime(time), style: TextStyle(fontSize: 10));
                  // final index = value.toInt();
                  // if (index < data.length) {
                  //   return Text(_formatTime(data[index].time), style: TextStyle(fontSize: 10));
                  // }
                  // return const Text('');
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  return Text(
                    BytesFormat.format(value.toInt(), decimals: 0),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 8),
                  );
                },
                minIncluded: false,
                maxIncluded: false,
                reservedSize: 30,
              ),
            ),
          ),
          borderData: FlBorderData(show: true),
          lineBarsData: [
            // 上传流量线
            LineChartBarData(
              spots: upSpots,
              dotData: const FlDotData(show: false),
              isCurved: false,
              color: appColors.uploadSpeed,
              barWidth: 2,
            ),
            // 下载流量线
            LineChartBarData(
              spots: downSpots,
              dotData: const FlDotData(show: false),
              isCurved: false,
              color: appColors.downloadSpeed,
              barWidth: 2,
            ),
          ],
        ),
      ),
    );
  }
}

class TrafficData {
  final DateTime time;
  final double up;
  final double down;
  TrafficData(this.time, this.up, this.down);
}

import 'package:clash_sing_app/src/common/sing_box_providers.dart';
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
        // if (_trafficData.length > 300) {
        //   _trafficData.removeRange(0, _trafficData.length - 200);
        // }
        return _buildLineChart();
      }
      return const SizedBox.shrink();
    }
  }

  Widget _buildLineChart() {
    return AspectRatio(
      aspectRatio: 2,
      child: LineChart(
        duration: const Duration(seconds: 1),
        LineChartData(
          gridData: FlGridData(show: true),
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
                  final index = value.toInt();
                  if (index < _trafficData.length) {
                    return Text(_formatTime(_trafficData[index].time), style: TextStyle(fontSize: 10));
                  }
                  return const Text('');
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
          minY: 0,
          lineBarsData: [
            // 上传流量线
            LineChartBarData(
              spots: _trafficData.asMap().entries.map((entry) {
                return FlSpot(entry.key.toDouble(), entry.value.up);
              }).toList(),
              dotData: FlDotData(show: false),
              isCurved: false,
              color: Colors.red,
              barWidth: 2,
            ),
            // 下载流量线
            LineChartBarData(
              spots: _trafficData.asMap().entries.map((entry) {
                return FlSpot(entry.key.toDouble(), entry.value.down);
              }).toList(),
              dotData: FlDotData(show: false),
              isCurved: false,
              color: Colors.blue,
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

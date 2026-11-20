import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:flutter_test/flutter_test.dart';

/// 日志页的搜索和「复制全部」用的两个函数。
void main() {
  final logs = <SingBoxLog>[
    const SingBoxLog(level: LogLevel.info, log: 'router: found process path: example'),
    const SingBoxLog(level: LogLevel.error, log: 'dns: exchange failed for example.com'),
    const SingBoxLog(level: LogLevel.warn, log: 'inbound/tun: connection closed'),
  ];

  test('空的搜索词：原样返回', () {
    expect(filterLogs(logs, ''), same(logs));
    expect(filterLogs(logs, '  '), same(logs));
  });

  test('按内容找，不分大小写', () {
    expect(filterLogs(logs, 'DNS').map((l) => l.log), ['dns: exchange failed for example.com']);
    expect(filterLogs(logs, 'example'), hasLength(2));
  });

  test('按级别名找', () {
    expect(filterLogs(logs, 'error').single.level, LogLevel.error);
  });

  test('没有匹配的：空', () {
    expect(filterLogs(logs, 'nothing-here'), isEmpty);
  });

  test('复制全部：一行一条，前面是级别', () {
    expect(logsAsText(logs.take(2).toList()),
        'INFO router: found process path: example\nERROR dns: exchange failed for example.com');
  });
}

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('testAnsiEscapeRegex', () {
    final log = '[36mINFO[0m[0003] [[38;5;154m1291246413[0m 0ms] inbound/tun[tun]: inbound connection from 172.19.0.1:42818';
    // final ansiEscapeRegex = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');
    debugPrint(log.replaceAll(ansiEscapeRegex, ''));
  });
}
import 'dart:io';

import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_option_row.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 行内选值按真实的字宽排：选项最多的「日志等级」一行，在 960 宽的画布上、
/// 去掉左右页边以后，正常字号下一行排得下，不折成两行。
///
/// 单独一个文件：这里载入了 App 的字体，同一个文件里别的测试按测试字体量出的宽度会变。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  Future<void> pumpRow(WidgetTester tester, Brightness brightness) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: tvTheme(brightness, connected: false),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvStyle.pageX),
            child: Align(
              alignment: Alignment.topCenter,
              child: TvOptionRow<LogLevel?>(
                key: const ValueKey('row'),
                title: '日志等级',
                options: [
                  ('默认', null),
                  for (final e in LogLevel.values) (e.name, e),
                ],
                value: null,
                onPick: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('日志等级的 9 个选项在 960 宽的画布上排成一行（汉字按一个字宽算）', (tester) async {
    await pumpRow(tester, Brightness.light);
    final chips = find.descendant(of: find.byKey(const ValueKey('row')), matching: find.byType(TvCard));
    final n = LogLevel.values.length + 1;
    expect(chips, findsNWidgets(n));
    final tops = {for (var i = 0; i < n; i++) tester.getTopLeft(chips.at(i)).dy.round()};
    expect(tops, hasLength(1), reason: '选项折成了 ${tops.length} 行');

    // 测试环境没有汉字字体，汉字量出来不到一个字宽；真机上的汉字字体一个字占一个字宽。
    // 把差的补回来：标题变宽，选项能用的宽度变窄；「默认」变宽，这一排变长。
    double shortBy(String text, double fontSize) => text.length * fontSize - tester.getSize(find.text(text)).width;
    final wrap = tester.getRect(find.byType(Wrap));
    final room = wrap.width - shortBy('日志等级', TvStyle.title);
    final used = tester.getRect(chips.at(n - 1)).right - tester.getRect(chips.at(0)).left + shortBy('默认', TvStyle.body);
    expect(used, lessThanOrEqualTo(room), reason: '真机上这一排要 ${used.toStringAsFixed(1)}，只有 ${room.toStringAsFixed(1)}');
  });
}

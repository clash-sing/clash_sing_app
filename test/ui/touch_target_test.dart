import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 可点的东西高度不小于 48（这套界面自己定的下限）。
void main() {
  testWidgets('节点块：名字只有一行时也有 48 高', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 340,
              child: ProxyTile(name: 'hy2', delay: 0, tested: false, radius: BorderRadius.zero, onTap: () {}),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ProxyTile)).height, greaterThanOrEqualTo(48));
  });

  // 这一条只扫源码里写成数字的 `itemHeight:` / `minHeight:`。它查不到：写成 `height:` 的、
  // 用常量或算式的、可点范围靠 `minTouch` 保证的。所以它只是一道兜底，不证明「所有可点的
  // 东西都不小于 48」；那要靠各处渲染后量（上面那条和各页自己的测试）。
  test('手机端源码里写成数字的 itemHeight / minHeight 没有小于 48 的（白名单里的除外）', () {
    // 只是装饰、或者可点范围由外层另行保证到 48 的，列在这里并写明原因
    const allowed = <String, String>{
      'lib/src/ui/main/mobile/floating_bar.dart:minHeight: 44': '底部栏的项：可点高度由 SlideStrip 的 minTouchHeight 保证到 48',
      'lib/src/ui/append_rules/mobile/original_rule_item.dart:minHeight: 0': '不是可点的块：OverflowBox 的约束，用来让展开的文字画出去',
    };
    final found = <String>[];
    final dirs = [
      for (final d in Directory('lib/src/ui').listSync(recursive: true))
        // Windows 上路径分隔符是反斜杠：先统一成正斜杠再判断，不然一个文件都扫不到、空转通过
        if (d is File && d.path.endsWith('.dart') && d.path.replaceAll('\\', '/').contains('/mobile/')) d,
    ];
    expect(dirs.length, greaterThan(10), reason: '没有扫到手机端的源码文件（要从仓库根目录运行）');
    final pattern = RegExp(r'\b(itemHeight|minHeight): (\d+(?:\.\d+)?)\b');
    for (final file in dirs) {
      for (final match in pattern.allMatches(file.readAsStringSync())) {
        final value = double.parse(match.group(2)!);
        final key = '${file.path.replaceAll('\\', '/')}:${match.group(1)}: ${match.group(2)}';
        if (value < 48 && !allowed.containsKey(key)) found.add(key);
      }
    }
    expect(found, isEmpty, reason: '这些地方的高度小于 48：\n${found.join('\n')}');
    // 白名单里的条目要真的还在源码里：过期了就删掉，不留着替以后的新问题放行
    final sources = {for (final f in dirs) f.path.replaceAll('\\', '/'): f.readAsStringSync()};
    for (final key in allowed.keys) {
      final split = key.indexOf(':');
      final path = key.substring(0, split), text = key.substring(split + 1);
      expect(sources[path]?.contains(text), isTrue, reason: '白名单过期了：$key');
    }
  });
}

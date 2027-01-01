import 'dart:io';

import 'package:clash_sing_app/src/ui/widgets/flag_image_codes.dart';
import 'package:flutter_test/flutter_test.dart';

/// 随包的国旗图（assets/flags/，由 scripts/extract_flag_images.py 从 emoji 字体里取出）。
void main() {
  final dir = Directory('assets/flags');

  Set<String> pngCodes() => {
    for (final f in dir.listSync().whereType<File>())
      if (f.path.endsWith('.png')) f.uri.pathSegments.last.replaceAll('.png', ''),
  };

  test('代码里登记的国旗和目录里的图一一对应', () {
    expect(kFlagImageCodes, isNotEmpty);
    expect(pngCodes(), kFlagImageCodes);
    for (final code in kFlagImageCodes) {
      expect(code, matches(RegExp(r'^[a-z]{2}$')));
    }
  });

  test('常见地区都有图；界面上不画的旗、字体不认识的组合不放图', () {
    expect(kFlagImageCodes, containsAll(['hk', 'jp', 'us', 'sg', 'gb', 'de']));
    expect(kFlagImageCodes, isNot(contains('tw')));
    // ZZ 不是任何地区：字体把它排成通用的「未知旗」
    expect(kFlagImageCodes, isNot(contains('zz')));
  });

  test('每张图都是 PNG', () {
    const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (final code in kFlagImageCodes) {
      final head = File('assets/flags/$code.png').readAsBytesSync().take(8).toList();
      expect(head, signature, reason: '$code.png');
    }
  });

  test('目录里除了图只有许可证；许可证是 OFL 1.1 全文', () {
    final others = {
      for (final f in dir.listSync())
        if (!f.path.endsWith('.png')) f.uri.pathSegments.last,
    };
    expect(others, {'LICENSE.txt'});
    final license = File('assets/flags/LICENSE.txt').readAsStringSync();
    expect(license, contains('Noto Color Emoji'));
    expect(license, contains('SIL OPEN FONT LICENSE Version 1.1'));
    expect(license, contains(File('assets/fonts/LICENSE-NotoColorEmoji.txt').readAsStringSync().trim()));
  });

  test('国旗图打进 Windows 和 macOS 的包，不打进安卓的', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('    - path: assets/flags/\n      platforms:\n        - windows\n        - macos\n    #'));
  });
}

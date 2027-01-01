import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框和下拉框的一圈灰线：和框里的底色、框外面的底色都要 3:1 以上（非文字的最低对比度）。
void main() {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
  }

  for (final brightness in Brightness.values) {
    for (final connected in [false, true]) {
      test('${brightness.name}，${connected ? '已连接' : '没连接'}', () {
        final tone = AppTone.resolve(brightness, connected: connected, desktop: true);
        final line = DesktopLook.fieldLine(tone);
        for (final (name, ground) in [
          ('框里', DesktopLook.fill(tone)),
          ('内容面、对话框', DesktopLook.sheet(tone, brightness)),
          ('设置页的卡片', DesktopLook.group(tone)),
        ]) {
          expect(contrast(line, ground), greaterThanOrEqualTo(3), reason: name);
        }
      });
    }
  }
}

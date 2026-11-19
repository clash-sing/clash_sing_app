import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 拼块规则：贴着整组外轮廓角的那个角是大圆角，其余是小圆角。
void main() {
  const big = Radius.circular(28);
  const small = Radius.circular(8);

  test('一列里的第一块上边大，最后一块下边大，中间的都小', () {
    expect(tileRadius(index: 0, count: 3), const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(tileRadius(index: 1, count: 3), const BorderRadius.all(small));
    expect(tileRadius(index: 2, count: 3), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
  });

  test('只有一块：四个角都大', () {
    expect(tileRadius(index: 0, count: 1), const BorderRadius.all(big));
  });

  test('两列：四个外角各归一块', () {
    expect(tileRadius(index: 0, count: 4, columns: 2).topLeft, big);
    expect(tileRadius(index: 0, count: 4, columns: 2).topRight, small);
    expect(tileRadius(index: 1, count: 4, columns: 2).topRight, big);
    expect(tileRadius(index: 2, count: 4, columns: 2).bottomLeft, big);
    expect(tileRadius(index: 3, count: 4, columns: 2).bottomRight, big);
  });

  test('两列但最后一行只有一块：右下角没有块贴着外轮廓的角，所以都不大', () {
    expect(tileRadius(index: 2, count: 3, columns: 2).bottomLeft, big);
    expect(tileRadius(index: 2, count: 3, columns: 2).bottomRight, small);
    expect(tileRadius(index: 1, count: 3, columns: 2).bottomRight, small);
  });

  test('可以指定这一组上边或下边还接着别的块', () {
    final r = tileRadius(index: 0, count: 2, joinTop: true);
    expect(r.topLeft, small);
    expect(r.topRight, small);
    expect(tileRadius(index: 1, count: 2, joinBottom: true).bottomLeft, small);
  });
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 留在页面上的失败说明 [note]，下面一行「查看解决办法」，点了用浏览器打开 [url]。
///
/// 说明和这一行是同一块可点的地方（[longNote] 除外）：两行小字加起来刚好够 48 高，不用另外占一个 48。
/// [url] 是 null（没有对应的帮助页）时只有说明，不能点。
class FailureHelp extends StatelessWidget {
  const FailureHelp({
    super.key,
    required this.note,
    required this.url,
    required this.color,
    this.linkKey,
    this.semanticLabel,
    this.longNote = false,
    this.linkBesideButton = false,
  });

  final Widget note;
  final String? url;

  /// 「查看解决办法」的字色。
  final Color color;
  final Key? linkKey;

  /// 读屏的名称；不给时读说明和「查看解决办法」。
  final String? semanticLabel;

  /// 说明有好几行：只有「查看解决办法」那一行可点。红字看不出能点，整段都可点时，
  /// 想点别的（例如设为当前）的人容易误开网页。
  final bool longNote;

  /// [longNote] 时用：右边有一颗键和「查看解决办法」并排，字在 48 高的正中间，和键对齐。
  /// 没有时字靠上，挨着它说的那段说明。
  final bool linkBesideButton;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    if (url == null) return note;
    final link = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            S.of(context).viewHelp,
            style: TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w700, color: color),
          ),
        ),
        const SizedBox(width: 4),
        // 打开的是网页
        ExcludeSemantics(child: Icon(CsIcons.openInNew, size: 13, color: color)),
      ],
    );
    Widget pressable(Widget child) => Pressable(
      key: linkKey,
      link: true,
      semanticLabel: semanticLabel,
      tapHint: S.of(context).opensInBrowser,
      // 默认的描边色和当前订阅那一块的底色相同
      focusColor: color,
      onTap: () => launchUrl(Uri.parse(url)),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: child),
    );
    if (longNote) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            note,
            pressable(
              linkBesideButton
                  ? link
                  : Align(
                      alignment: AlignmentDirectional.topStart,
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(padding: const EdgeInsets.only(top: 6), child: link),
                    ),
            ),
          ],
        ),
      );
    }
    return pressable(
      Padding(
        // 上面多留一点：字号调大时，说明不和上一行小字挤成一段
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [note, const SizedBox(height: 2), link],
        ),
      ),
    );
  }
}

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 留在页面上的失败说明 [note]，下面一行两个动作：「查看解决办法」用浏览器打开 [url]，
/// 「复制问题」把 [problem] 放进剪贴板，贴给 AI 问。
///
/// 可点的只有这两处字：说明是红字，看不出能点，它所在的那一块点了可能是别的事（例如设为当前）。
/// [url] 是 null（没有对应的帮助页）时只有说明。
class FailureHelp extends StatelessWidget {
  const FailureHelp({
    super.key,
    required this.note,
    required this.url,
    required this.problem,
    required this.color,
    this.linkKey,
    this.copyKey,
    this.subject,
    this.besideButton = false,
  });

  final Widget note;
  final String? url;
  final String? problem;

  /// 两个动作的字色。
  final Color color;
  final Key? linkKey;
  final Key? copyKey;

  /// 是谁的失败（订阅名）：一页上有好几处时，读屏在动作后面念它。
  final String? subject;

  /// 右边有一颗键和这一行并排：字在 48 高的正中间，和键对齐。没有时字靠上，挨着它说的那段说明。
  final bool besideButton;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final problem = this.problem;
    if (url == null) return note;
    final l10n = S.of(context);
    final style = TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w700, color: color);
    Widget action(String label, {Key? key, String? tapHint, required VoidCallback onTap, Widget? icon, double gap = 0}) => Pressable(
      key: key,
      link: true,
      semanticLabel: subject == null ? label : '$label${l10n.a11ySeparator}$subject',
      tapHint: tapHint,
      // 默认的描边色和当前订阅那一块的底色相同
      focusColor: color,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: besideButton ? AlignmentDirectional.centerStart : AlignmentDirectional.topStart,
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: EdgeInsetsDirectional.only(top: besideButton ? 0 : 6, end: gap),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(label, style: style)),
                if (icon != null) ...[const SizedBox(width: 4), ExcludeSemantics(child: icon)],
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          note,
          // 字号调大、放不下时，「复制问题」折到下一行。两处之间的空隙算在前一处里：
          // 这一行外面整块可点，手指落在空隙里不该点中别的事
          Wrap(
            children: [
              action(
                l10n.viewHelp,
                key: linkKey,
                tapHint: l10n.opensInBrowser,
                onTap: () => launchUrl(Uri.parse(url)),
                // 打开的是网页
                icon: Icon(CsIcons.openInNew, size: 13, color: color),
                gap: 16,
              ),
              if (problem != null)
                action(
                  l10n.copyProblem,
                  key: copyKey,
                  onTap: () => copyText(context, problem, message: l10n.problemCopied),
                  icon: Icon(CsIcons.contentCopy, size: 13, color: color),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

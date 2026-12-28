import 'dart:math' as math;

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 留在页面上的失败说明 [note]，下面一行两颗小胶囊：「查看解决办法」用浏览器打开 [url]，
/// 「复制问题」把 [problem] 放进剪贴板，贴给 AI 问。
///
/// 能点的只有胶囊：说明是红字，看不出能点，它所在的那一块点了可能是别的事（例如设为当前）。
/// [url] 是 null（没有对应的帮助页）时只有说明，[trailing] 也不画：由外面自己排。
class FailureHelp extends StatelessWidget {
  const FailureHelp({
    super.key,
    required this.note,
    required this.url,
    required this.problem,
    required this.color,
    required this.fill,
    this.linkKey,
    this.copyKey,
    this.subject,
    this.trailing,
    this.trailingWidth = 0,
  });

  final Widget note;
  final String? url;
  final String? problem;

  /// 两颗胶囊的字色。
  final Color color;

  /// 胶囊的底色。
  final Color fill;
  final Key? linkKey;
  final Key? copyKey;

  /// 是谁的失败（订阅名）：一页上有好几处时，读屏在动作后面念它。
  final String? subject;

  /// 和动作同一行、靠右的一颗键（订阅条目的「重试」）。
  final Widget? trailing;

  /// [trailing] 有多宽：一行放不放得下三颗要先知道。
  final double trailingWidth;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final problem = this.problem;
    if (url == null) return note;
    final l10n = S.of(context);
    final trailing = this.trailing;
    // 右边有键时，这一行的高度写死，字号和那颗键一样封顶
    final scaler = trailing == null ? MediaQuery.textScalerOf(context) : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final style = CapsuleLabel.styleOf(CapsuleSize.action, color).copyWith(fontSize: _fontSize);
    // 胶囊平时 32 高，在 48 高的可点范围里，上下各空 8（鼠标操作的平台上胶囊和可点的高度一样）。
    // 跟着系统字号长高（高度取整，和 [Capsule] 一样）后空隙不够 8 的，另外补上
    // （右边有键时胶囊不长高）
    final height = CapsuleSize.action.heightOn(context, grow: trailing == null);
    final air = math.max(0.0, 8 - math.max(0.0, pointerExtent(48) - height) / 2);
    Widget action(String label, IconData? icon, {Key? key, String? tapHint, required VoidCallback onTap}) => Capsule(
      key: key,
      size: CapsuleSize.action,
      padding: const EdgeInsets.symmetric(horizontal: _side),
      grow: trailing == null,
      color: fill,
      focusColor: color,
      semanticLabel: subject == null ? label : '$label${l10n.a11ySeparator}$subject',
      tapHint: tapHint,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CjkLift(
            text: label,
            fontSize: _fontSize,
            child: Text(label, maxLines: 1, textScaler: scaler, style: style),
          ),
          if (icon != null) ...[const SizedBox(width: _iconGap), Icon(icon, size: _icon, color: color)],
        ],
      ),
    );
    double widthOf(String label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final width = painter.width + _side * 2;
      painter.dispose();
      return width;
    }

    // 两颗胶囊之间的空隙不算点中外面的那一块（例如设为当前）
    Widget actions({required bool icons}) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () {},
      child: Wrap(
        spacing: _between,
        runSpacing: air,
        children: [
          action(
            l10n.viewHelp,
            // 打开的是网页
            icons ? CsIcons.openInNew : null,
            key: linkKey,
            tapHint: l10n.opensInBrowser,
            onTap: () => launchUrl(Uri.parse(url)),
          ),
          if (problem != null)
            action(
              l10n.copyProblem,
              icons ? CsIcons.contentCopy : null,
              key: copyKey,
              onTap: () => copyText(context, problem, message: l10n.problemCopied),
            ),
        ],
      ),
    );
    final bare = widthOf(l10n.viewHelp) + (problem == null ? 0 : _between + widthOf(l10n.copyProblem));
    final withIcons = bare + (_iconGap + _icon) * (problem == null ? 1 : 2);
    // 鼠标操作的平台上这两颗平时没有底，看得见的是字：往左挪出内边距，字和上面那一句对齐
    Widget hung({required bool icons}) => isDesktopPlatform && fill == AppTone.of(context).card
        ? Transform.translate(offset: const Offset(-_side, 0), child: actions(icons: icons))
        : actions(icons: icons);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          note,
          LayoutBuilder(
            builder: (context, box) {
              if (trailing == null) {
                // 屏窄、字长，一行放不下时先去掉图标，再放不下才折行
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: air),
                  child: hung(icons: withIcons <= box.maxWidth),
                );
              }
              // 三颗放得进一行：两颗靠左、按胶囊的宽度（右边空着的地方不归它们），右边是那颗键。
              // 放不下时那颗键另起一行，三颗都靠左
              final room = box.maxWidth - _beside - trailingWidth;
              final oneLine = bare <= room;
              final pair = hung(icons: withIcons <= (oneLine ? room : box.maxWidth));
              return Padding(
                padding: EdgeInsets.only(top: air),
                child: oneLine
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: pair),
                          ),
                          const SizedBox(width: _beside),
                          trailing,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [pair, trailing],
                      ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 和「重试」这类动作一样大；鼠标操作的平台上跟着那里的小字。
  static double get _fontSize => isDesktopPlatform ? 12 : CapsuleSize.action.fontSize;
  static const double _side = 10;
  static const double _icon = 13;
  static const double _iconGap = 4;
  static const double _between = 6;

  /// 两颗胶囊和右边那颗键之间至少空多少。
  static const double _beside = 8;
}

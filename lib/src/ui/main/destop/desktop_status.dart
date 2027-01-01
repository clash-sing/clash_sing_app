import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏网速那一行最宽的写法（读数最多三位整数，见 speed_history.dart 的 pairSpeeds）。
const String _widestSpeedLine = '↓ 999.9 MB/s   ↑ 999.9 MB/s';

/// 侧栏里电源键上面的读数。读数不带底色，直接写在侧栏上，不能点。
///
/// 连着时：当前节点、出站模式、上下行网速——在哪一页都看得到走的是哪里。
/// 上一次没连上时：写为什么（提示条几秒就没了，原因要留着），下面一行去看日志。
/// 别的时候什么都不写。
class DesktopStatus extends StatelessWidget {
  const DesktopStatus({
    super.key,
    this.node,
    this.mode,
    this.uplink,
    this.downlink,
    this.failure,
    this.reason,
    this.noReason,
    this.onLogs,
  });

  /// 没连上时写给人看的原因。[detail] 是内核给的那一行；拿不到时为 null（由调用的地方决定写什么）。
  static String? reasonText(S l10n, VpnErrorKind failure, String? detail) => switch (failure) {
    VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
    // 写下一步（检查网络后重试），下面接原文：是哪一份规则、卡在哪一步
    VpnErrorKind.ruleSetDownload =>
      detail == null || detail.isEmpty ? l10n.connectFailRuleSetHint : '${l10n.connectFailRuleSetHint}\n$detail',
    VpnErrorKind.configMissing => l10n.connectFailNoConfig,
    VpnErrorKind.serviceNotRunning => l10n.connectFailNoService,
    // 下面接原文：是哪个文件
    VpnErrorKind.kernelFiles =>
      detail == null || detail.isEmpty ? l10n.connectFailKernelFiles : '${l10n.connectFailKernelFiles}\n$detail',
    // 常见的几种先写一句看得懂的话，下面照旧写内核的原文（排查要用它，日志里也有这一行）
    VpnErrorKind.other =>
      detail == null || detail.isEmpty
          ? null
          : switch (VpnErrorText.hintOf(detail)) {
              VpnErrorHint.portInUse => '${VpnErrorText.portInUse(l10n, detail)}\n$detail',
              VpnErrorHint.badConfig => '${l10n.connectFailBadConfig}\n$detail',
              VpnErrorHint.kernelNotStarted => '${l10n.connectFailKernel}\n$detail',
              null => detail,
            },
  };

  /// 当前节点的名字。
  final String? node;

  /// 出站模式（已经是界面语言）。
  final String? mode;

  /// 上行、下行网速，带单位（如「1.2 MB/s」）；还没有数据时为 null。
  final String? uplink;
  final String? downlink;

  /// 上一次没连上的类别；不为 null 时只写失败原因。
  final VpnErrorKind? failure;

  /// 没连上的具体原因（一行）。没有权限、读不到配置、连不上系统服务不用它（见 [reasonText]）；规则集下载失败写在说明句下面；
  /// 其余的失败写它，没有才写「连接失败」。
  final String? reason;

  /// 说不出原因时写什么；不给就写「连接失败」。
  final String? noReason;

  /// 失败时「看日志」点了做什么。
  final VoidCallback? onLogs;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final small = TextStyle(fontSize: AppType.s12, height: 1.35, color: tone.mut);
    final failure = this.failure;
    if (failure != null) {
      // 下面的状态词已经写着「连接失败」：这里写为什么。拿不到原因时才重复那四个字
      final reason = reasonText(l10n, failure, this.reason) ?? noReason ?? l10n.connectFailed;
      final style = small.copyWith(color: tone.bad, fontWeight: FontWeight.w600);
      // 前面有一句「怎么办」时（见 [reasonText]）分开排：那一句最多 3 行，下面的原文至少露出 1 行
      // （那一句可能让人把原文发出去），加起来仍是 4 行
      final cut = reason.indexOf('\n');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 出现时读给读屏：提示条消失以后，原因留在这里
          Semantics(
            liveRegion: true,
            child: cut < 0
                ? Text(
                    reason,
                    key: const ValueKey('desktop-status-failure'),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  )
                : Column(
                    key: const ValueKey('desktop-status-failure'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(reason.substring(0, cut), maxLines: 3, overflow: TextOverflow.ellipsis, style: style),
                      Text(reason.substring(cut + 1), maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                    ],
                  ),
          ),
          if (onLogs != null)
            TextButton(
              key: const ValueKey('desktop-status-logs'),
              onPressed: onLogs,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
                // 可点的高度按 48 算（平板也走这个框架）
                tapTargetSize: MaterialTapTargetSize.padded,
                foregroundColor: tone.ink,
                // 按钮的字样不和主题合并：从主题的这一档改字号，字体和汉字的回退表才和别处一样
                textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: AppType.s12, fontWeight: FontWeight.w700),
              ),
              child: Text(l10n.viewLogs),
            ),
        ],
      );
    }
    final node = this.node;
    if (node == null && mode == null) return const SizedBox.shrink();
    final up = uplink, down = downlink;
    // 触屏：和主页那一行同样的顺序，上行在前
    final speeds = ['↓ ${down ?? '--'}', '↑ ${up ?? '--'}'];
    final ordered = isDesktopPlatform ? speeds : speeds.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (node != null)
          FullTextTip(
            message: displayNodeName(node),
            child: Text(
              splitNodeName(node).primary,
              key: const ValueKey('desktop-status-node'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              semanticsLabel: '${l10n.selectedProxy}${l10n.a11ySeparator}${spokenNodeName(node, l10n.a11ySeparator)}',
              style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: tone.ink),
            ),
          ),
        if (mode != null)
          // 只写一个值分不出是什么（侧栏里还有「代理模式」）：前面写上「出站模式」。
          // 一行放不下时（英文、字号调大）换到第二行，不让省略号把模式值吃掉。
          // 鼠标操作的平台上名称淡、值是正文色；平板上整行和下面的网速一个样
          Text.rich(
            isDesktopPlatform
                ? labeledValueSpan(context, l10n.clashMode, mode!)
                : TextSpan(text: l10n.labeledValue(l10n.clashMode, mode!)),
            key: const ValueKey('desktop-status-mode'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: isDesktopPlatform ? small.copyWith(color: tone.ink) : small,
          ),
        if (mode != null)
          // 鼠标操作的平台下行在前：放不下时被省略的是上行。读屏不读箭头。
          // 第一个数还没到时这一行也占着：数到了才长出来的话，会把上面的节点名顶一下
          Semantics(
            label: up == null || down == null ? null : l10n.a11ySpeed(up.replaceAll('/s', ''), down.replaceAll('/s', '')),
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) {
                  final style = small.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
                  // 一行写不下最宽的读数时（字号调大、窗口默认宽），下行、上行各占一行。
                  // 按最宽的读数定，不按此刻的数：数变长变短时这一块不跟着长高变矮
                  final oneLine = textLineWidth(context, _widestSpeedLine, style) <= box.maxWidth;
                  return Text(
                    ordered.join(oneLine ? '   ' : '\n'),
                    key: const ValueKey('desktop-status-speed'),
                    maxLines: oneLine ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// 侧栏底部那一块（[DesktopStatus]）出现、撤掉、换成另一种时的过渡。
///
/// 连上以后节点名和出站模式出现在状态词的上面：高度先平滑地长出来（不是一下子把上面的导航
/// 顶开），位置够了内容再淡入。断开时反过来：内容先淡出，再收回高度。哪一边都不会露出被切了
/// 一半的字。[kind] 是这一块现在是哪一种（没有、读数、失败原因）：种类没变、只是内容在变
/// （节点换了、网速在跳）时不做过渡。
/// 系统关了动画时直接换。
class StatusReveal extends StatelessWidget {
  const StatusReveal({super.key, required this.kind, this.empty = false, required this.child});

  final Object kind;

  /// [child] 是不是什么都没有（这一块正在收起来）。
  final bool empty;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    // 看得见的范围由正在变的外框高度定：收起时里面那一层已经是零高，退场的那一份比它高，
    // 要画到它外面（所以里面不裁），再由这一层按外框裁掉
    return ClipRect(
      child: AnimatedSize(
        duration: Motion.select,
        // 长出来用前六成，收回去用后六成
        curve: empty ? const Interval(0.4, 1, curve: Motion.slide) : const Interval(0, 0.6, curve: Motion.slide),
        // 这一块贴着下面的状态词：从下沿往上长
        alignment: AlignmentDirectional.bottomStart,
        clipBehavior: Clip.hardEdge,
        child: AnimatedSwitcher(
          duration: Motion.select,
          // 淡入在后四成；退场的倒着走，在前四成淡完
          switchInCurve: const Interval(0.6, 1),
          switchOutCurve: const Interval(0.6, 1),
          // 高度只跟着新的那一份走；退场的那一份贴着下沿原位淡出，不撑着高度
          layoutBuilder: (current, previous) => Stack(
            alignment: AlignmentDirectional.bottomStart,
            clipBehavior: Clip.none,
            children: [
              // 退场的那一份不进读屏，也不接键盘焦点
              for (final p in previous)
                Positioned(left: 0, right: 0, bottom: 0, child: ExcludeFocus(child: ExcludeSemantics(child: p))),
              ?current,
            ],
          ),
          child: KeyedSubtree(key: ValueKey(kind), child: child),
        ),
      ),
    );
  }
}

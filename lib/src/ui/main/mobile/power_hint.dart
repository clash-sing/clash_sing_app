import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:material_ui/material_ui.dart';

/// 底板上、电源键上方的那句话什么时候写出来。
///
/// 前提：在主页上、有订阅、并且没连着（未连接，或连接失败）。没有订阅时电源键是「添加
/// 订阅」，这句话不成立；别的页面有自己的内容，底板上不写。
///
/// 未连接时它是「按右下角的电源键连接」：给第一次用的人看的引导，不是常驻的装饰——
/// 天天用的人不需要每次打开都看到它：
/// - 从没连上过（[everConnected] 为假）：常驻，直到第一次连上。
/// - 连上过以后：只在人点了「要连接才能用」的东西、电源键鼓一下的那几秒里出现（[nudged]）。
///
/// 连接失败时它是上一次为什么没连上、该怎么办（见 [PowerHint.failure]）：这不是引导，
/// 一直留到下一次开始连接、换订阅或删订阅（`VpnState.failure` 清掉）为止。
bool powerHintShown({
  required ConnectionPhase phase,
  required bool hasSubscription,
  required bool onHome,
  required bool everConnected,
  required bool nudged,
}) =>
    onHome &&
    hasSubscription &&
    (phase == ConnectionPhase.failed || (phase == ConnectionPhase.idle && (!everConnected || nudged)));

/// 主页内容的底边在屏幕上的位置（由主页报上来；0 = 还不知道）。
///
/// 那句话写在内容后面一层。内容够高、盖到它的时候（矮窗口、分屏、字号很大）不显示：
/// 露半截比不露更糟，电源键鼓一下和读屏播报都还在；连接失败时提示条照旧弹（见下一个变量）。
final ValueNotifier<double> homeContentBottom = ValueNotifier<double>(0);

/// 连接失败的原因现在能不能写在电源键上方：在主页、有订阅、没被内容盖住，上面也没有压着整页或对话框。
///
/// [VpnErrorListener] 靠它决定没有 VPN 权限、或者认得出原因的连接失败时弹不弹提示条：
/// 这一行写得出来就不弹（提示条正好盖住它，同一件事说两遍）；写不出来（在别的页、被盖住、不是手机形态）就照旧弹，
/// 不能什么都不说。规则集下载失败、读不到配置文件时照旧弹。
final ValueNotifier<bool> powerHintCanShowFailure = ValueNotifier<bool>(false);

/// 管 [PowerHint] 什么时候出现：记下「连上过没有」，听电源键被提示的信号，
/// 看主页内容有没有盖到它。
class PowerHintHost extends StatefulWidget {
  const PowerHintHost({
    super.key,
    required this.phase,
    this.failure,
    this.failureDetail,
    required this.hasSubscription,
    required this.onHome,
    required this.textRight,
    required this.arrowCenterFromRight,
  });

  final ConnectionPhase phase;

  /// 上一次连接为什么失败（[phase] 是连接失败时才用）。
  final VpnErrorKind? failure;

  /// 失败的原文（见 `VpnState.failureDetail`）。
  final String? failureDetail;
  final bool hasSubscription;
  final bool onHome;
  final double textRight;
  final double arrowCenterFromRight;

  /// 被提示以后留多久。
  static const Duration linger = Duration(seconds: 3);

  @override
  State<PowerHintHost> createState() => _PowerHintHostState();
}

class _PowerHintHostState extends State<PowerHintHost> {
  bool _nudged = false;
  Timer? _timer;

  /// 主页内容没有盖到这句话。
  bool _fits = true;

  /// 现在（或者淡出前最后）写的是哪一句：失败的原因，或者引导句（空）。
  VpnErrorKind? _content;
  String? _detail;

  @override
  void initState() {
    super.initState();
    powerNudge.addListener(_onNudge);
    homeContentBottom.addListener(_recheck);
    _remember();
  }

  void _recheck() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final fits = homeContentBottom.value <= box.localToGlobal(Offset.zero).dy + 0.5;
    if (fits != _fits) setState(() => _fits = fits);
  }

  @override
  void didUpdateWidget(PowerHintHost old) {
    super.didUpdateWidget(old);
    _remember();
    // 已经在连了：提示到此为止
    if (old.phase != widget.phase && _nudged) {
      _timer?.cancel();
      _nudged = false;
    }
  }

  /// 连上了：记下来，以后不再常驻。
  void _remember() {
    if (widget.phase == ConnectionPhase.connected && !SettingsStorage.instance.everConnected) {
      SettingsStorage.instance.everConnected = true;
    }
  }

  void _onNudge() {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _nudged = true);
    _timer = Timer(PowerHintHost.linger, () {
      if (mounted) setState(() => _nudged = false);
    });
  }

  @override
  void dispose() {
    powerNudge.removeListener(_onNudge);
    homeContentBottom.removeListener(_recheck);
    _timer?.cancel();
    powerHintCanShowFailure.value = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 自己的位置变了（转屏、字号变了）也要重新看一次；重建很少，不是每帧
    WidgetsBinding.instance.addPostFrameCallback((_) => _recheck());
    // 上面压着整页或对话框时看不到这一行。读一下当前路由，被盖住、重新露出来时会重建
    final bool uncovered = ModalRoute.isCurrentOf(context) ?? true;
    powerHintCanShowFailure.value = _fits && widget.onHome && widget.hasSubscription && uncovered;
    final visible =
        _fits &&
        powerHintShown(
          phase: widget.phase,
          hasSubscription: widget.hasSubscription,
          onHome: widget.onHome,
          everConnected: SettingsStorage.instance.everConnected,
          nudged: _nudged,
        );
    // 淡出的那一段（Motion.fade）里写的还是刚才那一句：不在消失的途中换成另一句话
    if (visible) {
      _content = widget.phase == ConnectionPhase.failed ? (widget.failure ?? VpnErrorKind.other) : null;
      _detail = widget.failureDetail;
    }
    return PowerHint(
      visible: visible,
      failure: _content,
      failureDetail: _detail,
      textRight: widget.textRight,
      arrowCenterFromRight: widget.arrowCenterFromRight,
    );
  }
}

/// 写在页面底板上的一句话：怎么连；连接失败时是为什么没连上、该怎么办。
/// 什么时候出现见 [powerHintShown]。
///
/// 它不在任何可以点的块里面（有底色的才能点，这句话只是说明），在主页下半截空着的地方、
/// 电源键的正上方，下面一个小箭头指着电源键。页面内容在它上面一层：内容多的时候会盖过它
/// （没连着时主页内容很短，盖不到）。
///
/// 引导句是淡色的；失败的那一句是报警红，按电源键的地方就是说原因的地方：
/// 「规则集下载失败，再点一次重试」。一行放不下就两行、靠右（上面原因、下面怎么办）；
/// 两行还放不下只留原因。没有 VPN 权限时怎么办写得更具体（「再点一次，在系统提示里点
/// 「确定」」），而且放不下时整句折行写全：手机上这种失败不弹提示条（见
/// [powerHintCanShowFailure]）。不是 liveRegion：失败由阶段播报说一次，原因由提示条或
/// `VpnErrorListener` 的播报说一次，这里是给读屏逐项浏览时读的。
class PowerHint extends StatelessWidget {
  const PowerHint({
    super.key,
    required this.visible,
    this.failure,
    this.failureDetail,
    required this.textRight,
    required this.arrowCenterFromRight,
  });

  final bool visible;

  /// 不为空：写失败的那一句（[VpnErrorKind.other] 看 [failureDetail]：说得明白的写那一句，
  /// 认不出的只写「再点一次重试」）。为空：写引导句。
  final VpnErrorKind? failure;

  /// 失败的原文。
  final String? failureDetail;

  /// 文字的右边离屏幕右边多远（和页面内容的右边对齐）。
  final double textRight;

  /// 箭头的中心离屏幕右边多远（电源键的中心）。
  final double arrowCenterFromRight;

  static const double _arrow = 18;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final failure = this.failure;
    final color = failure == null ? tone.mut : tone.bad;
    final style = TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w600, color: color);
    final String? reason = switch (failure) {
      VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
      VpnErrorKind.ruleSetDownload => l10n.connectFailRuleSet,
      VpnErrorKind.configMissing => l10n.connectFailNoConfig,
      VpnErrorKind.serviceNotRunning => l10n.connectFailNoService,
      VpnErrorKind.kernelFiles => l10n.connectFailKernelFiles,
      VpnErrorKind.other => VpnErrorText.sentenceOf(l10n, failureDetail ?? ''),
      _ => null,
    };
    Text text(String data, {Key? key, int maxLines = 1}) => Text(
      data,
      key: key,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
      style: style,
    );
    const lineKey = ValueKey('power-hint-text');
    final Widget words;
    if (failure == null) {
      words = Text(l10n.tapPowerHint, textAlign: TextAlign.right, style: style);
    } else if (reason == null) {
      words = text(l10n.retryHint, key: lineKey, maxLines: 2);
    } else if (failure == VpnErrorKind.configMissing ||
        failure == VpnErrorKind.serviceNotRunning ||
        failure == VpnErrorKind.kernelFiles) {
      // 这几句自己写了怎么办，不再接「再点一次重试」（和没给权限一样留 4 行，后半句是怎么办）
      words = text(reason, key: lineKey, maxLines: 4);
    } else if (failure == VpnErrorKind.other) {
      // 同上。英文、2 倍字号时更长，写全：怎么办在最后
      words = text(reason, key: lineKey, maxLines: 12);
    } else {
      // 没给 VPN 权限：说清楚再点一次以后要在系统提示里点「确定」（手机上这一句是唯一的提示，
      // 不再另弹提示条，见 VpnErrorListener）
      final retry = failure == VpnErrorKind.permissionDenied ? l10n.retryHintAllowVpn : l10n.retryHint;
      final sentence = l10n.connectFailThen(reason, retry);
      words = LayoutBuilder(
        builder: (context, box) {
          // 和 Text 自己排的时候一样量：系统开了粗体，字会更宽
          var measured = DefaultTextStyle.of(context).style.merge(style);
          if (MediaQuery.boldTextOf(context)) {
            measured = measured.merge(const TextStyle(fontWeight: FontWeight.bold));
          }
          bool fits(String data) {
            final painter = TextPainter(
              text: TextSpan(text: data, style: measured),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final ok = painter.width <= box.maxWidth;
            painter.dispose();
            return ok;
          }

          if (fits(sentence)) return text(sentence, key: lineKey);
          const reasonKey = ValueKey('power-hint-reason');
          if (!fits(reason) || !fits(retry)) {
            // 没给 VPN 权限：手机上没有提示条兜底，「怎么办」那半句不能丢，整句折行写全
            if (failure == VpnErrorKind.permissionDenied) return text(sentence, key: lineKey, maxLines: 4);
            return text(reason, key: reasonKey, maxLines: 2);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              text(reason, key: reasonKey),
              text(retry, key: const ValueKey('power-hint-retry')),
            ],
          );
        },
      );
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
          child: Column(
            key: const ValueKey('power-hint'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: EdgeInsets.only(left: 14, right: textRight),
                child: words,
              ),
              Padding(
                padding: EdgeInsets.only(right: arrowCenterFromRight - _arrow / 2),
                child: Icon(CsIcons.expandMore, size: _arrow, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

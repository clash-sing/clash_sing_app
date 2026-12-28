import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart' show scaledExtent;
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 图的量程：不小于 [bytes] 的最近一个「整」数（1、2、5 乘以 10 的若干次方，单位 KB 或 MB）。
/// 量程是整数，换量程的次数少，图不会跟着每一个新数上下抖。
int niceCeiling(num bytes) {
  if (bytes <= 0) return 1024;
  final unit = bytes < 1024 * 1024 ? 1024 : 1024 * 1024;
  final v = bytes / unit;
  final e = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  final m = v / e;
  final step = m <= 1
      ? 1
      : m <= 2
      ? 2
      : m <= 5
      ? 5
      : 10;
  // 「1000 KB」写成 1 MB
  if (unit == 1024 && step * e >= 1000) return 1024 * 1024;
  return math.max(1024, (step * e * unit).round());
}

/// 画曲线前把每秒的数平滑一下（指数平均）：走势连贯，尖峰削矮一些但还在。[last] 是上一秒平滑后的数。
/// 只用于画线；读数和鼠标悬停给的都是原始的数。
double smoothSpeed(double? last, num next, {double k = 0.55}) =>
    last == null ? next.toDouble() : last + (next - last) * k;

/// 最近一段时间每秒的上下行速度（字节每秒）。只留最近 [capacity] 个。
class SpeedSamples {
  static const int capacity = 60;

  final List<int> _down = [];
  final List<int> _up = [];

  int get length => _down.length;
  int downAt(int i) => _down[i];
  int upAt(int i) => _up[i];

  void add({required int down, required int up}) {
    _down.add(down);
    _up.add(up);
    if (_down.length > capacity) {
      _down.removeAt(0);
      _up.removeAt(0);
    }
  }

  void clear() {
    _down.clear();
    _up.clear();
  }

  /// 这一段里最大的一个速度：图的量程。全是 0 时返回 1，不除以零。
  int get peak {
    var m = 1;
    for (var i = 0; i < _down.length; i++) {
      m = math.max(m, math.max(_down[i], _up[i]));
    }
    return m;
  }
}

/// 手上的流量状态是不是这一次连接自己的。
///
/// 连接状态里留着上一次连接最后一条流量状态：新连接刚连上、它自己的第一条还没到时，读到的
/// 是那一条。鼠标操作的平台上常驻的绑定（见 DesktopLogBinding）每次状态变化都来报一次；
/// 图表、侧栏、窄窗口的读数都看这里，不各判各的。
abstract final class LiveTraffic {
  static final ValueNotifier<bool> fresh = ValueNotifier(false);

  /// 鼠标停在曲线上的那一秒：几秒前（0 是最新的一秒）。没有停着是 null。
  /// 曲线写它，上面的两个读数读它：停着的时候读数换成那一秒的。
  static final ValueNotifier<int?> scrub = ValueNotifier(null);

  /// 这一次连接是什么时候连上的：看到「连接中」变成「已连接」的那一刻。App 打开时内核已经连着
  /// （没看到连接中）就不知道，是 null；不是已连接时也是 null。主页「本次」那一行读它。
  static final ValueNotifier<DateTime?> since = ValueNotifier(null);

  /// 取现在的时刻。测试里换成固定的。
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static void track(VpnState previous, VpnState current) {
    if (current.proxyState is! ProxyStarted) {
      since.value = null;
    } else if (previous.proxyState is ProxyStarting) {
      since.value = clock();
    }
    if (current.proxyState is! ProxyStarted) {
      fresh.value = false;
    } else if (previous.proxyState is ProxyStarted && !identical(previous.clientStatus, current.clientStatus)) {
      // 连着的时候状态对象换了：是这一次连接自己的
      fresh.value = true;
    }
  }
}

/// 两个网速用同一个单位写（取大的那个的单位）：「2.5 MB」和「0.2 MB」一眼比得出大小，
/// 「2.5 MB」和「219.8 KB」比不出。返回（下行的数，上行的数，单位）。
(String, String, String) pairSpeeds({required int down, required int up}) {
  const units = ['B', 'KB', 'MB', 'GB'];
  final top = math.max(down, up);
  var i = 0;
  var div = 1.0;
  // 写出来会到 1000 就进下一个单位：读数最多三位整数（「1023.9 KB」写不下）。
  // 一位小数四舍五入，所以门槛是 999.95
  while (i < units.length - 1 && top >= div * (i == 0 ? 1000 : 999.95)) {
    div *= 1024;
    i++;
  }
  String write(int v) => i == 0 ? '$v' : (v / div).toStringAsFixed(1);
  return (write(down), write(up), units[i]);
}

/// [pairSpeeds] 带上单位写成两段：（「3.2 MB/s」，「0.2 MB/s」）。侧栏那一行用。
(String, String) pairSpeedLabels({required int down, required int up}) {
  final (d, u, unit) = pairSpeeds(down: down, up: up);
  return ('$d $unit/s', '$u $unit/s');
}

/// 此刻的网速和最近一分钟的走势。
///
/// 主页那一排格子里的一格。上面是下行、上行两个数；下面一排细柱，一秒一根，深色是下行，
/// 叠在上面浅色的是上行。
/// 量程跟着这一分钟里最大的一个走。断开以后清空。
class SpeedHistory extends StatefulWidget {
  const SpeedHistory({super.key, this.hero = false}) : waveFill = null, waveLine = null, waveTrail = null;

  /// 只画最近一分钟下行的曲线：线下面是同色、往下淡到没有的一片。[fill] 是它所在的面的颜色
  /// （圆点外面的一圈用它和线隔开）。「此刻」是 [line]，越旧越接近 [trail]（不给就是同一个颜色）。
  /// 没有数据时是贴着底的一条平线。
  const SpeedHistory.wave({super.key, required Color fill, required Color line, Color? trail})
    : hero = false,
      waveFill = fill,
      waveLine = line,
      waveTrail = trail ?? line;

  final Color? waveFill;
  final Color? waveLine;
  final Color? waveTrail;

  /// 曲线最右边留多宽：「此刻」那个圆点画在离右边这么远的地方，不贴着边被裁掉。
  static const double waveTail = 18;

  /// 主页上的排法：「下载」「上传」各一个大数，用同一个单位；不画下面的柱子（那里有整条的曲线）。
  final bool hero;

  @override
  State<SpeedHistory> createState() => _SpeedHistoryState();
}

class _SpeedHistoryState extends State<SpeedHistory> {
  final _samples = SpeedSamples();
  final _tick = ValueNotifier(0);

  // —— 只有曲线用 ——
  /// 新来的一秒从右边滑进来：0 到 1。不在滑的时候是 1。
  final _slide = ValueNotifier<double>(1);

  /// 滑一次用多久：滑满一秒，正好接上下一个数，曲线匀速连续地往左走。
  /// 整条线贴着基线（没有流量、只有零星流量）、窗口不可见（最小化、别的页面盖着）或系统关了动画时不出帧。
  static const _slideTime = Duration(seconds: 1);

  /// 这一次滑动均匀地画几帧：竖着每挪 [_pixelsPerFrame] 个像素、横着每挪 [_pixelsAcross] 个像素一帧，
  /// 见 [_framesFor]。网速平稳时线一秒只横着走十几到二十几个像素，十帧就看着是连续的；大起大落时最多
  /// 每秒 [_maxFrames] 帧。
  /// 最少 [_minFrames] 帧：再少的话「此刻」的光晕看得出一级一级；60 Hz 屏幕上正好每 6 次刷新一帧。
  /// Windows 上每一帧都要重画整个窗口，帧数就是开销，由下面四个数决定。
  /// 位置按这一帧的时间算，帧早一点晚一点线都在该在的地方。
  int _frames = _maxFrames;
  static const _maxFrames = 30;
  static const _minFrames = 10;
  static const _pixelsPerFrame = 2;
  static const _pixelsAcross = 3;

  /// 下一帧的定时器提前这么久到期：60 Hz 屏幕半次刷新，排上的帧正好落在该画的那次刷新上。
  static const _frameLead = Duration(milliseconds: 8);

  /// 曲线这一块的大小；还没排版时是空的。
  Size _area = Size.zero;

  Timer? _frameTimer;
  int? _frameCallback;

  /// 这一次滑动的第一帧的时间；还没画第一帧时是 null。
  Duration? _slideFrom;
  bool _sliding = false;

  /// 这一块现在能不能动：被别的页面盖着（[TickerMode] 关着）时不要帧。
  bool _tickersOn = true;

  /// 这一次滑完时的量程（字节每秒）。换量程时每个点从 [_from] 里的高度走到新量程下的高度，
  /// 不是量程的数自己慢慢变：大小差几百倍时，那样整条线第一帧就塌到底。
  double _scaleTo = _quiet + 0.0;

  /// 整条线正贴着基线。再来一秒还是贴着时画出来的一模一样，不重画。
  bool _flat = false;

  /// 上一次建的时候读数写的是什么，见 [_reading]。来了新的状态、写出来还一样时不重建。
  Object? _shown;

  /// 每秒不到这么多字节的，曲线上画成没有流量：系统的后台流量断断续续，几百个字节也画的话，
  /// 没有人在用的时候线也一直在动。读数照常写原来的数。
  static const _quiet = 10 * 1024;

  /// 曲线画的数：减掉 [_quiet] 再平滑。减掉而不是抹成 0：刚超过时线从底下慢慢起来，不跳。
  /// 每来一秒算一个，以后不再变：每次都从头算的话，最旧的一秒移走时左边一段会跟着跳。
  /// 比 [_samples] 多留两个：一个正从左边滑出去，它左边再留一个，滑完丢掉时看得见的线不变弯法。
  final _smooth = <double>[];

  /// 这一次滑动开始时每个点有多高（0 到 1），和 [_smooth] 一一对应：来新的一秒时线正画在哪里，就从哪里接着走。
  final _from = <double>[];

  /// 第 [i] 个点走到 [e]（0 是滑动开始，1 是滑完）时有多高：0 到 1。
  double _heightOf(int i, double e) => _from[i] + (_heightIn(_scaleTo, _smooth[i]) - _from[i]) * e;

  /// 滑动走到哪里了：0 到 1，两头慢中间快。
  double get _eased => Curves.easeInOut.transform(_slide.value);

  void _addSmooth(int down) {
    // 上一次滑动一帧也没画过（窗口收着、被别的页面盖着时照样来数）：按已经滑完算，
    // 不然这几秒的点全堆在盖住那一刻的高度，露出来时再一起散开
    final e = _sliding && _slideFrom == null ? 1.0 : _eased;
    for (var i = 0; i < _from.length; i++) {
      _from[i] = _heightOf(i, e);
    }
    // 新的点从上一秒那个点的高度起步；第一个数从基线升上去
    _from.add(_from.lastOrNull ?? 0);
    final v = smoothSpeed(_smooth.lastOrNull, math.max(0, down - _quiet));
    // 平滑的尾巴永远到不了 0：小到在图上看不出就当没有，流量停了以后量程才换得回来，见 [_advance]
    _smooth.add(v < _quiet / 100 ? 0 : v);
    if (_smooth.length > SpeedSamples.capacity + 2) {
      _smooth.removeAt(0);
      _from.removeAt(0);
    }
  }

  bool get _wave => widget.waveFill != null;

  @override
  void initState() {
    super.initState();
    LiveTraffic.scrub.addListener(_onScrub);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.valuesOf(context).enabled;
    if (on == _tickersOn) return;
    _tickersOn = on;
    if (!on) {
      _cancelFrame();
    } else if (_sliding) {
      // 盖着的时候时间照走：按现在的时间接着画。盖着时来过新数的，最新的一秒从头滑进来
      _queueFrame();
    }
  }

  void _queueFrame() {
    if (_frameCallback != null || !_tickersOn) return;
    _frameCallback = SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  void _cancelFrame() {
    _frameTimer?.cancel();
    _frameTimer = null;
    final id = _frameCallback;
    if (id != null) SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    _frameCallback = null;
  }

  void _onFrame(Duration now) {
    _frameCallback = null;
    if (!mounted || !_sliding) return;
    final from = _slideFrom ??= now;
    final t = ((now - from).inMicroseconds / _slideTime.inMicroseconds).clamp(0.0, 1.0);
    _slide.value = t;
    if (t >= 1) {
      _sliding = false;
      return;
    }
    final gap = _slideTime ~/ _frames;
    final elapsed = now - from;
    // 这一帧可能比该画的时刻早一点：按最近的一个算，不然同一个时刻会画两帧
    final next = gap * ((elapsed.inMicroseconds / gap.inMicroseconds).round() + 1);
    _frameTimer = Timer(next - elapsed - _frameLead, () {
      _frameTimer = null;
      _queueFrame();
    });
  }

  void _onScrub() {
    // 读数那一份跟着换；曲线那一份只重画
    if (!mounted) return;
    if (_wave) {
      _tick.value++;
    } else if (widget.hero) {
      setState(() {});
    }
  }

  /// 来了一个新数（或清空了）：曲线从上一秒滑到这一秒，量程跟着换。
  void _advance() {
    if (!_wave) return;
    final peak = _smooth.fold<double>(0, math.max);
    final want = math.max(_quiet, niceCeiling(peak)).toDouble();
    // 大的数移走以后，左边还剩它平滑的尾巴：等尾巴不比这一分钟里的数高了，量程才变小，
    // 不然尾巴一边往外滑，一边跟着量程一次次放大
    final seen = Iterable.generate(_samples.length, _samples.downAt).fold(0, math.max) - _quiet;
    if (want > _scaleTo || peak <= math.max(0, seen) * 1.1) _scaleTo = want;
    // 整条线贴着基线、高不到半个像素：滑了也看不出，不为它出帧
    final flat = _heightIn(_scaleTo, peak) * _area.height < 0.5;
    final same = flat && _flat && _samples.length > 0;
    _flat = flat && _samples.length > 0;
    final still = !mounted || MediaQuery.disableAnimationsOf(context) || _samples.length == 0 || flat;
    _cancelFrame();
    _sliding = false;
    if (still) {
      _slide.value = 1;
    } else {
      _frames = _framesFor();
      _slide.value = 0;
      _slideFrom = null;
      _sliding = true;
      _queueFrame();
    }
    if (!same) _tick.value++;
  }

  /// 这一秒要画几帧，线才看着是连续的。
  int _framesFor() {
    if (_area.isEmpty) return _maxFrames;
    // 竖着走得最远的一个点：「此刻」从上一秒的高度走到这一秒的，换量程时整条线一起走
    var rise = 0.0;
    for (var i = 0; i < _smooth.length; i++) {
      rise = math.max(rise, (_heightOf(i, 1) - _from[i]).abs());
    }
    final step = (_area.width - SpeedHistory.waveTail) / (SpeedSamples.capacity - 1);
    final frames = math.max(step / _pixelsAcross, rise * _area.height / _pixelsPerFrame);
    return frames.ceil().clamp(_minFrames, _maxFrames);
  }

  /// [v] 在量程 [scale] 下有多高：0 到 1。
  static double _heightIn(double scale, double v) => math.min(1.0, v / scale);

  @override
  void dispose() {
    LiveTraffic.scrub.removeListener(_onScrub);
    // 鼠标还停在曲线上时曲线被撤掉：系统不会再报「移开」，自己清掉，不留着旧的「几秒前」。
    // 放到这一帧之后：现在正在收拾部件树，不能让别的部件重建
    if (_wave && LiveTraffic.scrub.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => LiveTraffic.scrub.value = null);
    }
    _cancelFrame();
    _slide.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _onState(VpnState state) {
    final status = state.clientStatus;
    if (state.proxyState is! ProxyStarted) {
      if (_samples.length > 0) {
        _samples.clear();
        _smooth.clear();
        _from.clear();
        _advance();
      }
      return;
    }
    if ((isDesktopPlatform && !LiveTraffic.fresh.value) || status == null || !status.trafficAvailable) return;
    _samples.add(down: status.downlink, up: status.uplink);
    _addSmooth(status.downlink);
    _advance();
  }

  /// 两个读数现在写什么：平时是最新的一秒；鼠标停在曲线上时是那一秒的（原始的数，不是平滑以后的）。
  /// [ago] 是几秒前，没有停着是 null；没有数时 [down]、[up] 是 null。
  ({int? down, int? up, int? ago}) _reading(VpnState state) {
    final status = state.clientStatus;
    final live = (!isDesktopPlatform || LiveTraffic.fresh.value) && status != null && status.trafficAvailable;
    final ago = widget.hero ? LiveTraffic.scrub.value : null;
    if (ago != null && ago < _samples.length) {
      final at = _samples.length - 1 - ago;
      return (down: _samples.downAt(at), up: _samples.upAt(at), ago: ago);
    }
    return (down: live ? status.downlink : null, up: live ? status.uplink : null, ago: null);
  }

  /// [_reading] 写出来的字。字节数差一点、写出来一样的算没变。
  static Object _written(({int? down, int? up, int? ago}) r) => (
    r.down == null || r.up == null ? null : pairSpeeds(down: r.down!, up: r.up!),
    r.down == null ? null : BytesFormat.format(r.down!, decimals: 1),
    r.up == null ? null : BytesFormat.format(r.up!, decimals: 1),
    r.ago,
  );

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final shown = _reading(context.read<VpnBloc>().state);
    _shown = _written(shown);
    // 数字做大、单位做小：这是一个读数，先读到的是数
    final number = TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: tone.ink,
      height: 1.15,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final small = TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: tone.mut);
    final hint = TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w400, color: tone.mut, height: 1.3);
    // 主页上的一个大数：上面一行小字写是什么，单位比数小一截。窗口窄、系统文字放大时整个缩小，不截断
    Widget big(String title, String? value, String unit) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: hint),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            TextSpan(
              text: value ?? '--',
              style: AppType.numerals(fontSize: 30, color: tone.ink, height: 1.2),
              children: [
                if (value != null)
                  TextSpan(
                    text: ' $unit/s',
                    style: Theme.of(context).textTheme.labelLarge!
                        .copyWith(fontSize: AppType.s13, color: tone.ink, letterSpacing: 0),
                  ),
              ],
            ),
            maxLines: 1,
          ),
        ),
      ],
    );
    Widget reading(String mark, int? bytes) {
      // 「2.5 MB」拆成数和单位
      final parts = bytes == null ? const ['--'] : BytesFormat.format(bytes, decimals: 1).split(' ');
      return Text.rich(
        TextSpan(
          text: '$mark ',
          style: small,
          children: [
            TextSpan(text: parts.first, style: number),
            if (parts.length > 1) TextSpan(text: ' ${parts.sublist(1).join(' ')}/s', style: small),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    // 鼠标停在曲线上时，两个读数和读屏的那一句都是那一秒的
    final (down: downBytes, up: upBytes, :ago) = shown;
    final spoken = downBytes != null && upBytes != null
        ? l10n.a11ySpeed(BytesFormat.format(upBytes, decimals: 1), BytesFormat.format(downBytes, decimals: 1))
        : null;

    return BlocListener<VpnBloc, VpnState>(
      // 内核每秒报一次状态：每来一次记一个点
      // 新不新由 LiveTraffic 判断（常驻的绑定先于这里收到同一次状态变化）
      listenWhen: (previous, current) =>
          !identical(previous.clientStatus, current.clientStatus) || previous.proxyState != current.proxyState,
      listener: (context, state) {
        _onState(state);
        // 曲线自己重画；读数写出来不一样了才重建
        if (mounted && !_wave && _written(_reading(state)) != _shown) setState(() {});
      },
      child: _wave
          ? ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) {
                  _area = box.biggest;
                  final step = (box.maxWidth - SpeedHistory.waveTail) / (SpeedSamples.capacity - 1);
                  return MouseRegion(
                    onHover: (e) {
                      if (_samples.length == 0 || step <= 0) return;
                      final ago = ((box.maxWidth - SpeedHistory.waveTail - e.localPosition.dx) / step).round();
                      LiveTraffic.scrub.value = ago.clamp(0, _samples.length - 1);
                    },
                    onExit: (_) => LiveTraffic.scrub.value = null,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _WavePainter(
                          this,
                          Listenable.merge([_tick, _slide]),
                          fill: widget.waveFill!,
                          line: widget.waveLine!,
                          trail: widget.waveTrail!,
                          mark: tone.ink,
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 读屏：读成一句，不读箭头；不设 liveRegion（每秒都在变）
                Semantics(
                  // 停在以前的某一秒上：把「几秒前」也读出来
                  label: spoken != null && ago != null && ago > 0 ? '$spoken, ${l10n.secondsAgo(ago)}' : spoken,
                  child: ExcludeSemantics(
                    // 格子够宽时两个数并排；窄的时候各占一行，都写得全
                    child: LayoutBuilder(
                      builder: (context, box) {
                        if (widget.hero) {
                          final pair = downBytes != null && upBytes != null
                              ? pairSpeeds(down: downBytes, up: upBytes)
                              : null;
                          final past = ago != null && ago > 0;
                          // 每一格至少这么宽：数字的位数在变，「上传」不跟着左右挪
                          Widget cell(String title, String? value) => Flexible(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: math.min(box.maxWidth / 3, scaledExtent(context, 136)),
                              ),
                              child: big(title, value, pair?.$3 ?? ''),
                            ),
                          );
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              cell(l10n.download, pair?.$1),
                              const SizedBox(width: 12),
                              cell(l10n.upload, pair?.$2),
                              // 鼠标停在曲线上：写这是几秒前的数
                              if (past) ...[
                                const SizedBox(width: 12),
                                Text(l10n.secondsAgo(ago), maxLines: 1, style: hint),
                              ],
                            ],
                          );
                        }
                        final down = reading('↓', downBytes);
                        final up = reading('↑', upBytes);
                        if (box.maxWidth >= 260) {
                          return Row(
                            children: [
                              Flexible(child: down),
                              const SizedBox(width: 14),
                              Flexible(child: up),
                            ],
                          );
                        }
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [down, up]);
                      },
                    ),
                  ),
                ),
                if (!widget.hero) ...[
                  const SizedBox(height: 6),
                  // 只是画：读屏已经有上面那一句
                  ExcludeSemantics(
                    child: SizedBox(
                      height: 24,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _BarsPainter(_samples, _tick, down: tone.sel, up: tone.mut, base: tone.track),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// 最近一分钟下行的曲线：一条平滑、从右往左流的线，线下面一片同色往下淡掉。
///
/// 它不是一张要读数的图：没有刻度，没有图例。它让人一眼看出数据在走、大致的起伏；
/// 精确的数在上面的两个读数里，鼠标停在线上时读数换成那一秒的。
class _WavePainter extends CustomPainter {
  _WavePainter(
    this.state,
    Listenable repaint, {
    required this.fill,
    required this.line,
    required this.trail,
    required this.mark,
  })
    : super(repaint: repaint);

  final _SpeedHistoryState state;
  final Color fill;
  final Color line;

  /// 旧的那一头的颜色。
  final Color trail;

  /// 鼠标停着时那条竖线的颜色。
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = state._samples;
    final n = samples.length;
    // 线留一点余量，不贴着上下边被裁掉
    final base = size.height - 1.5;
    const top = 8.0;
    final head = size.width - SpeedHistory.waveTail;
    final step = head / (SpeedSamples.capacity - 1);
    final top0 = Path();
    Offset? now;
    // 每个点现在的高度，和 [_SpeedHistoryState._smooth] 一一对应
    final ys = <double>[];
    var left = 0.0;
    if (n == 0) {
      top0
        ..moveTo(0, base)
        ..lineTo(size.width, base);
    } else {
      final m = state._smooth.length;
      final t = state._slide.value;
      final e = state._eased;
      for (var i = 0; i < m; i++) {
        ys.add(base - state._heightOf(i, e) * (base - top));
      }
      // 新来的一秒从右边滑进来：旧的点整体往左走，最右边那个点从上一秒的高度走到这一秒的高度
      double x(int i) => head - (m - 1 - i) * step + (1 - t) * step;
      final pts = <Offset>[
        // 第一个数还看得见：连上以前没有流量，线贴着基线，从第一个数的前一秒才开始往上
        if (m <= SpeedSamples.capacity + 1) Offset(x(-1), base),
        for (var i = 0; i < m - 1; i++) Offset(x(i), ys[i]),
        Offset(head, ys.last),
      ];
      // 从左边缘起笔；最旧的一秒已经滑出去一部分时从它那里起笔，左边缘以外的不画
      left = math.min(0, pts.first.dx);
      top0.moveTo(left, pts.first.dy);
      _monotone(top0, pts);
      top0.lineTo(size.width, pts.last.dy);
      now = pts.last;
    }
    final area = Path.from(top0)
      ..lineTo(size.width, size.height)
      ..lineTo(left, size.height)
      ..close();
    // 滑出左边缘的那一段不画
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, -size.height, size.width, size.height * 2));
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            line.withValues(alpha: line.a * 0.42),
            trail.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    // 线越旧越淡，颜色也从 [line] 过渡到 [trail]
    canvas.drawPath(
      top0,
      Paint()
        ..shader = LinearGradient(
          colors: [
            trail.withValues(alpha: trail.a * 0.35),
            Color.lerp(trail, line, 0.55)!,
            line,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    if (now != null) {
      // 此刻：每来一个新数，外面一圈光晕散开一次
      final t = state._slide.value;
      if (t < 0.7) {
        final a = t / 0.7;
        canvas.drawCircle(now, 5 + a * 11, Paint()..color = line.withValues(alpha: line.a * 0.22 * (1 - a)));
      }
      canvas.drawCircle(now, 6, Paint()..color = fill);
      canvas.drawCircle(now, 3.6, Paint()..color = line);
    }
    // 鼠标停着的那一秒：一条竖线和线上的一个点
    final ago = LiveTraffic.scrub.value;
    if (ago != null && ago > 0 && ago < n && ys.isNotEmpty) {
      // 曲线在滑的时候旧的点整体偏右：标记跟着偏同样多，圆点落在线上
      final x = (head - ago * step).roundToDouble() + 0.5 + (1 - state._slide.value) * step;
      final yy = ys[ys.length - 1 - ago];
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = mark.withValues(alpha: 0.4));
      canvas.drawCircle(Offset(x, yy), 6, Paint()..color = fill);
      canvas.drawCircle(Offset(x, yy), 4, Paint()..color = line);
    }
  }

  /// 不过冲的平滑曲线（单调三次）：两个点之间不会鼓出比它们更高或更低的包。
  static void _monotone(Path path, List<Offset> p) {
    final n = p.length;
    if (n < 2) return;
    path.lineTo(p.first.dx, p.first.dy);
    final dx = [for (var i = 0; i < n - 1; i++) p[i + 1].dx - p[i].dx];
    final s = [for (var i = 0; i < n - 1; i++) dx[i] == 0 ? 0.0 : (p[i + 1].dy - p[i].dy) / dx[i]];
    final m = List<double>.filled(n, 0);
    m[0] = s[0];
    // 最右边那一点平着收：下一秒它变成倒数第二个点、右边的线从平的开始，弯法接得上
    m[n - 1] = 0;
    for (var i = 1; i < n - 1; i++) {
      if (s[i - 1] * s[i] <= 0) continue;
      // 两边坡度的平均，但不超过缓的那一边的三倍：不超过就一定不会过冲
      final avg = (s[i - 1] + s[i]) / 2;
      m[i] = avg.sign * math.min(avg.abs(), 3 * math.min(s[i - 1].abs(), s[i].abs()));
    }
    for (var i = 0; i < n - 1; i++) {
      final d = dx[i] / 3;
      path.cubicTo(
        p[i].dx + d,
        p[i].dy + m[i] * d,
        p[i + 1].dx - d,
        p[i + 1].dy - m[i + 1] * d,
        p[i + 1].dx,
        p[i + 1].dy,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.fill != fill || old.line != line || old.trail != trail || old.mark != mark;
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.samples, Listenable tick, {required this.down, required this.up, required this.base})
    : super(repaint: tick);

  final SpeedSamples samples;
  final Color down;
  final Color up;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    const n = SpeedSamples.capacity;
    final slot = size.width / n;
    final bar = math.max(1.0, slot - 1.5);
    final peak = samples.peak.toDouble();
    // 底下一条线：没有流量时这一块也不是空的
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), Paint()..color = base);
    // 新的在右边：还没攒满一分钟时左边空着
    final offset = n - samples.length;
    final downPaint = Paint()..color = down;
    final upPaint = Paint()..color = up;
    for (var i = 0; i < samples.length; i++) {
      final x = (offset + i) * slot;
      final d = samples.downAt(i) / peak * (size.height - 1);
      final u = samples.upAt(i) / peak * (size.height - 1);
      // 上行窄一些，叠在下行前面：两个都看得见
      if (d > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - 1 - d, bar, d), downPaint);
      if (u > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - 1 - u, math.max(1.0, bar / 2), u), upPaint);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.samples != samples || old.down != down || old.up != up;
}

/// 主页上「本次」那两行：这一次连接连了多久，下载、上传一共多少。
///
/// 只在看到了这一次连接的开始时写（见 [LiveTraffic.since]）：App 打开时内核已经连着的话，
/// 开始的时刻不知道，内核报的累计量也是从 App 开始读的时候算起的，写出来不是「这一次」的。
class SessionUsage extends StatelessWidget {
  const SessionUsage({super.key});

  /// 两行写什么：连了多久；下载、上传一共多少。
  static (String, String) _lines(S l10n, DateTime since, ClientStatus? status) {
    final elapsed = LiveTraffic.clock().difference(since);
    final minutes = elapsed.inMinutes % 60;
    final duration = elapsed.inMinutes < 1
        ? l10n.sessionUnderMinute
        : elapsed.inHours < 1
        ? l10n.sessionMinutes(minutes)
        : l10n.sessionHours(elapsed.inHours, minutes);
    // 重新连接后、这一次的第一条状态到之前，手上的还是上一次连接的累计量：不写，和大读数一样写「--」
    final live = (!isDesktopPlatform || LiveTraffic.fresh.value) && status != null && status.trafficAvailable;
    final down = live ? BytesFormat.format(status.downlinkTotal, decimals: 1) : '--';
    final up = live ? BytesFormat.format(status.uplinkTotal, decimals: 1) : '--';
    return (l10n.sessionDuration(duration), '↓ $down  ↑ $up');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DateTime?>(
      valueListenable: LiveTraffic.since,
      builder: (context, since, _) {
        if (since == null) return const SizedBox.shrink();
        // 内核每秒报一次累计量：跟着它刷新，时长也就跟着走
        final l10n = S.of(context);
        final style = TextStyle(fontSize: 12, color: AppTone.of(context).mut, height: 1.4);
        return BlocSelector<VpnBloc, VpnState, (String, String)>(
          selector: (state) => _lines(l10n, since, state.clientStatus),
          // 两行：上面连了多久，下面用了多少。窄的窗口里一行写不下；再窄、系统文字放大时整个缩小，不截断
          builder: (context, lines) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(lines.$1, maxLines: 1, softWrap: false, style: style),
                Text(lines.$2, maxLines: 1, softWrap: false, style: style),
              ],
            ),
          ),
        );
      },
    );
  }
}

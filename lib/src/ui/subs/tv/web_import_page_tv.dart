import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/fetch_subscription.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 用手机添加一次订阅的结果：落库后的订阅行，和导入时跳过了几个内核用不了的节点。
typedef WebImportResult = ({ProfileEntry? profile, int skipped});

/// TV 全屏的「用手机添加订阅」页：临时启动局域网 HTTP 服务，展示二维码与地址，
/// 等待手机扫码打开页面提交订阅链接后导入。
///
/// 等待时左边写三步和地址，右边一个大二维码；状态行写还剩多久失效（每秒改一次字）。
/// 各状态都不转圈：转圈要一直出帧，电视盒子上换成静止的图标和文字。
///
/// 状态机：idle（服务启动中）→ waiting（展示 URL）→ importing（收到提交、下载解析中）
/// → success / failed；waiting 期间没有提交则转 timeout。failed / timeout 可以重试，
/// 回到 idle 重新起服务；订阅已经落库、之后的步骤失败的，重试只补做那些步骤。服务超时是内部 stop（无回调），页面自起同长度兜底计时到点转 timeout 态。
///
/// [service] 与 [importProfile] 为可选注入点，仅供测试替换
/// （默认使用全局单例服务与真实 ProfileService 导入，生产行为不变）。
class WebImportPageTv extends StatefulWidget {
  const WebImportPageTv({super.key, this.service, this.importProfile});

  /// 导入 HTTP 服务；null 时使用全局单例 WebImportService.instance
  final WebImportService? service;

  /// 导入实现（订阅链接 + 名称 → 落库后的订阅行和跳过的节点数）；null 时走真实导入链
  final Future<WebImportResult> Function(Uri link, String? name)? importProfile;

  /// 导入结果 → 待落库的订阅行。
  @visibleForTesting
  static ProfileEntry entryFor(SubscriptionFetchResult result) => ProfileEntry(
    // id/userOrder 为占位：分别由 DB 自增与仓库计算
    id: 0,
    userOrder: 0,
    name: result.name,
    url: result.subscribeUrl,
    lastUpdated: DateTime.fromMillisecondsSinceEpoch(result.lastUpdated),
    outboundsCount: result.outboundsCount,
    uploadBytes: result.userInfo?.upload,
    downloadBytes: result.userInfo?.download,
    totalBytes: result.userInfo?.total,
    expireAt: result.userInfo?.expire,
    // 和手机添加页的默认值一样：不写的话自动更新永远不会到期（周期为空 = 不自动更新），
    // 电视上又没有编辑订阅的页面，用户自己改不了
    autoUpdateInterval: defaultAutoUpdateMinutes,
  );

  /// 新订阅的自动更新周期（分钟），和手机添加页表单的默认值一致。
  static const int defaultAutoUpdateMinutes = 1440;

  @override
  State<WebImportPageTv> createState() => _WebImportPageTvState();
}

/// 导入流程阶段
enum _ImportPhase { idle, waiting, importing, success, failed, timeout }

class _WebImportPageTvState extends State<WebImportPageTv> {
  /// 与 WebImportService.start 默认超时一致
  static const Duration _timeout = Duration(minutes: 5);

  _ImportPhase _phase = _ImportPhase.idle;
  Uri? _url;

  /// 兜底超时计时（service 内部 stop 无回调，页面到点自行转 timeout）
  Timer? _deadline;

  /// 成功态停留计时（[_successStay] 后返回列表页）
  Timer? _popTimer;

  /// 成功后在这一页停多久
  static const Duration _successStay = Duration(seconds: 4);

  /// 等待时状态行上的倒计时：只是显示，到点转超时仍由 [_deadline] 决定
  Timer? _ticker;
  int _secondsLeft = 0;

  /// 导入时跳过的节点个数：成功页上写一句「跳过 N 个配置有错或不支持的节点」。
  int _skipped = 0;

  /// 幂等防护：手机端重复提交时仅处理首个，防止重复导入/弹栈
  bool _submitHandled = false;

  /// failed 态下面那一句原因；没有就只写「导入失败」。
  String? _failureNote;

  /// [_failureNote] 是固定的整句（见 [_failureText]）：不限行数，放不下时滚动看完。
  bool _failureNoteFixed = false;

  /// failed 态旁边的二维码打开的帮助页；失败和订阅无关（取不到局域网地址、写配置文件出错）时没有。
  String? _failureHelp;

  /// 第几轮（重试会重新开始一轮）。上一轮还没走完的异步续体看到轮次变了，
  /// 就不再改页面状态、不再动服务。
  int _round = 0;

  /// 本轮已经落库的导入结果，和落库后还要不要「设为当前」。落库之后的步骤
  /// （刷新列表、设为当前）失败时，重试只补做这些步骤：订阅仓库每次导入都新增
  /// 一行，重新起服务、再导入一遍会留下两条同样的订阅。
  ({WebImportResult result, bool select})? _landed;

  /// 结果态里那颗按钮（failed / timeout 的「重试」、success 的「完成」）的焦点。
  final FocusNode _resultFocus = FocusNode();

  /// 实际使用的导入服务：测试注入独立实例，生产为全局单例
  WebImportService get _service => widget.service ?? WebImportService.instance;

  /// 实际使用的导入实现：测试注入 mock，默认走真实导入链
  Future<WebImportResult> Function(Uri link, String? name) get _importProfileImpl =>
      widget.importProfile ?? _importProfileReal;

  /// 默认导入实现：下载解析 → 组装行落库（同 AddSubscriptionCubit.saveSubscription
  /// 的导入链，返回落库后的订阅行供首启闭环「设为当前」使用，以及跳过的节点数供成功页显示）。
  static Future<WebImportResult> _importProfileReal(Uri link, String? name) {
    // TV 导入是新建订阅，尚无 profile 行：下载策略取全局默认值，结束后
    // 恢复全局（与 resolve 链「未定制 → 回退全局」及单请求收敛口径一致）。
    return withDownloadPolicy(
      download: () async {
        final result = await fetchSubscription(
          link: link,
          name: name,
          // 新订阅无按订阅 UA 定制，取全局默认（回退链同 resolveUserAgent）
          userAgent: SettingsStorage().userAgent,
        );
        final newId = await sl<ProfileRepository>().addProfile(
          entry: WebImportPageTv.entryFor(result),
          configJson: jsonEncode(result.singBox.toJson()),
        );
        return (profile: sl<ProfileRepository>().getProfile(newId), skipped: result.skippedOutbounds.length);
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _begin();
    // Android 17 起没有本地网络权限时，同一局域网的手机可能连不进导入服务
    // （系统的本地网络保护）。和连接入口一样只申请、不拦：被拒时检查函数自己给出说明，
    // 说明讲的是手机连不进导入页
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(webImportLocalNetworkPermissionChecker(context));
    });
  }

  /// 开始一轮：重置状态，起兜底计时和导入服务。
  void _begin() {
    final round = ++_round;
    _submitHandled = false;
    _failureNote = null;
    _failureNoteFixed = false;
    _failureHelp = null;
    _skipped = 0;
    _url = null;
    _landed = null;
    // start() 前先记录兜底计时（与 service 同 5 分钟）
    _deadline?.cancel();
    _secondsLeft = _timeout.inSeconds;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || round != _round || _secondsLeft <= 0) {
        t.cancel();
        return;
      }
      // 按已经过去的时间算，不逐次减：应用被系统冻结一段时间，漏掉的回调不补，
      // 但漏掉的次数算在 tick 里
      setState(() => _secondsLeft = math.max(0, _timeout.inSeconds - t.tick));
    });
    _deadline = Timer(_timeout, () {
      if (!mounted || round != _round) return;
      if (_phase == _ImportPhase.idle || _phase == _ImportPhase.waiting) {
        _ticker?.cancel();
        _stopOwnService();
        setState(() => _phase = _ImportPhase.timeout);
        _focusResultAfterFrame();
      }
    });
    _start(round);
  }

  /// 本页最近一次启动服务时的代次号；还没启动过时为 null。
  int? _serviceGeneration;

  /// 关停本页启动的服务；服务已被别的页面重新启动时不动它。
  Future<void> _stopOwnService() async {
    final generation = _serviceGeneration;
    if (generation != null) await _service.stopIfCurrent(generation);
  }

  /// 失败或超时后重试：订阅已经落库时只补做落库之后的步骤；
  /// 否则回到 idle 重新起服务。
  void _retry() {
    // 遥控器连按：第一下已经离开结果态，后面的不再重复补做
    if (_phase != _ImportPhase.failed && _phase != _ImportPhase.timeout) return;
    final landed = _landed;
    if (landed != null) {
      setState(() => _phase = _ImportPhase.importing);
      _finish(() async => landed);
      return;
    }
    setState(() => _phase = _ImportPhase.idle);
    _begin();
  }

  Future<void> _start(int round) async {
    // bind 失败 3 次或无局域网 IP 时返回 null → 直接失败态
    final starting = _service.start(onSubmit: (link, name) => _onSubmitted(round, link, name));
    // start 的同步部分已经定下这次启动的代次号：之后本页只关自己这一次启动的服务
    _serviceGeneration = _service.generation;
    final url = await starting;
    // 兜底计时到点已经转了超时态：迟到的启动结果不再改页面
    if (!mounted || round != _round || _phase != _ImportPhase.idle) return;
    if (url == null) {
      _deadline?.cancel();
      _ticker?.cancel();
      // 只有服务确认取不到局域网地址时才写这句；绑定端口失败等写错原因，
      // 用户会去查电视的网络
      final noLan = _service.noLanAddress;
      setState(() {
        _phase = _ImportPhase.failed;
        _failureNote = noLan ? S.of(context).webImportNoLanAddress : null;
        _failureNoteFixed = noLan;
      });
      _focusResultAfterFrame();
      return;
    }
    setState(() {
      _url = url;
      _phase = _ImportPhase.waiting;
    });
  }

  Future<void> _onSubmitted(int round, Uri link, String? name) async {
    // 幂等防护：首个有效提交后忽略后续（手机重复提交）
    if (_submitHandled || round != _round) return;
    _submitHandled = true;
    _deadline?.cancel();
    _ticker?.cancel();
    // 回调内不可先 stop()——stop 的 close(force:true) 会截断尚未
    // 刷出的 200 成功页（手机端会看到 connection reset）。先离开等待态，
    // 导入的网络请求天然有延迟，导入流程完成后再关停服务。
    // 订阅还在下载解析：显示「正在导入」，不能先说成功
    if (mounted) setState(() => _phase = _ImportPhase.importing);
    // 首启闭环：导入前无任何订阅时自动「设为当前」（镜像 add_subscription_vm
    // 的 saveSubscription 尾部三行），首页大开关与代理页导入后立即可用
    final hadProfile = sl<ProfileCubit>().state.profileId > 0;
    await _finish(() async {
      final result = await _importProfileImpl(link, name);
      // 订阅已经落库：之后的步骤失败时，重试从这里接着做
      final landed = (result: result, select: !hadProfile && result.profile != null);
      _landed = landed;
      return landed;
    });
  }

  /// [land] 给出已落库的导入结果（首次提交时由它导入落库，重试时直接给出上次的结果），
  /// 之后刷新订阅列表、导入前没有订阅时「设为当前」。都成功后进入成功态，
  /// 任何一步失败进入失败态。
  Future<void> _finish(Future<({WebImportResult result, bool select})> Function() land) async {
    // notifier 必须在 await 前捕获：导入耗时数秒，期间用户可能已退出页面，
    // ref 随 element 销毁，await 后再 ref.read 会抛 StateError。subsVMProvider
    // 实为 autoDispose（.g.dart 的 isAutoDispose 为 true），捕获的 notifier 在
    // 导入期间仍有效依赖常驻监听保活（由 SubsPageTv 常驻 watch 保活）；
    // riverpod 3.x 下页面退出仅暂停监听、不触发 autoDispose 销毁。
    // ProfileCubit 是 get_it 单例，无页面生命周期绑定，可安全跨 await 使用。
    final subsNotifier = sl<SubsCubit>();
    final profileCubit = sl<ProfileCubit>();
    try {
      final (:result, :select) = await land();
      subsNotifier.reload();
      if (select) {
        await profileCubit.select(result.profile!.id);
      }
      if (_exited) {
        // 页面已经退出：服务由 dispose 关停，这里只剩告诉用户结果。导入中离开的人
        // 看不到成功页，用提示条告诉他（失败时下面同样用提示条）
        final messenger = SnackBarUtil.messengerContext;
        if (messenger != null && messenger.mounted) SnackBarUtil.showSuccess(S.of(messenger).tvImportImportedToast);
        return;
      }
      setState(() {
        _skipped = result.skipped;
        _phase = _ImportPhase.success;
      });
      _focusResultAfterFrame();
      // 先等 300ms 再关停服务：关停是强制断开，导入瞬时完成时手机端的 200 结果页
      // 可能还没发完（和失败路径同一顺序）
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _stopOwnService();
      if (!mounted) return;
      // 成功态停留一会儿后返回列表页（按「完成」可以马上回去）
      _leaveAfterStay();
    } catch (e, st) {
      // 页面上只写归类后的原因，原始错误写进日志，排查时看得到
      AppLogger.w('网页导入失败', tag: 'WebImportPageTv', error: e, stackTrace: st);
      // 对齐成功路径的 flush 边距：importProfile 瞬时失败时 force close
      // 同样会截断手机端尚未刷出的 200 成功页
      await Future<void>.delayed(const Duration(milliseconds: 300));
      // 只关本页启动的那一次服务：页面已经退出、新打开的导入页重新启动了服务时不动它
      await _stopOwnService();
      if (_exited) {
        // 页面已经退出（在等待期间或关服务期间都算）：原因只能用提示条告诉用户
        final messenger = SnackBarUtil.messengerContext;
        if (messenger == null || !messenger.mounted) return;
        final l10n = S.of(messenger);
        // 订阅已经加好，失败的是后面的步骤（例如设为当前）：写成「导入失败」，人会再导入一遍
        if (_landed != null) {
          SnackBarUtil.showSuccess(l10n.tvImportImportedToast);
          return;
        }
        final reason = _failureText(l10n, e);
        SnackBarUtil.showError(reason == null ? l10n.webImportFailed : l10n.tvImportFailedBecause(reason.text));
        return;
      }
      // 原因写在页面上：电视上的提示条一闪而过，离得远来不及看
      setState(() {
        final reason = _failureText(S.of(context), e);
        _phase = _ImportPhase.failed;
        _failureNote = reason?.text;
        _failureNoteFixed = reason?.fixed ?? false;
        // 订阅已经加好、失败的是后面的步骤时，和订阅无关
        _failureHelp = _landed == null
            ? subscriptionHelpUrl(Localizations.localeOf(context), classifySyncFailure(e), certificatePage: true)
            : null;
      });
      _focusResultAfterFrame();
    }
  }

  /// 这一页已经退出。按了返回、路由还在退出动画里时页面仍然 mounted，但路由已经不再活动：
  /// 结果写在页面上会随页面一起消失，也要算作已经退出。
  bool get _exited => !mounted || ModalRoute.of(context)?.isActive == false;

  /// 进入结果态后，等这一帧画出「重试」或「完成」按钮，再把焦点交给它。
  ///
  /// autofocus 只在焦点作用域里还没有已聚焦的节点时生效：焦点已经
  /// 在别的控件上时，autofocus 不起作用，按确认键触发的是那个控件。
  /// 所以这里主动请求焦点。反过来，作用域里没有已聚焦节点时 autofocus 不看路由是不是
  /// 在最上面，导入页上面盖着对话框时会把焦点从对话框抢到下面的按钮上，所以按钮上
  /// 不用 autofocus；这里在导入页不是最上面的路由时不请求焦点。
  void _focusResultAfterFrame() {
    final round = _round;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || round != _round) return;
      if (_phase != _ImportPhase.failed && _phase != _ImportPhase.timeout && _phase != _ImportPhase.success) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      _resultFocus.requestFocus();
    });
  }

  /// 导入失败的原因：超时、连不上、证书没过写完整的一句（带下一步）；别的能归类的写类别
  /// （「链接失效」等，和订阅条目上的写法一致），
  /// 归不了类的下载错误（DioException）写和订阅下载失败一样的提示（有状态码时带上状态码），
  /// Dio 的原文是给开发者看的英文；其余归不了类的写原文第一行；原文也没有时返回 null。
  ///
  /// 文件错误也写原文：网页导入只收 http/https 链接，不会有「本地订阅文件读不了」，
  /// 这里抛出的文件错误是落库、设为当前时本机写配置文件失败，写成「文件读不了」是错的原因。
  ///
  /// fixed：超时、连不上、证书没过的那一句。句子是固定的，下一步写在后半句，页面上要能看完；
  /// 别的可能带着节点名或原文，长度不定，页面上限制行数。
  static ({String text, bool fixed})? _failureText(S l10n, Object error) {
    final failure = classifySyncFailure(error);
    // 这一行单独成句：「超时」看不出是谁超时，「证书问题」没有下一步。
    // 证书没过先核对日期和时间（不对时证书也通不过）；不提「设置」里的「允许不安全连接」：它管所有订阅
    if (failure == SyncFailure.unreachable) return (text: l10n.errSubscriptionNetworkUnreachable, fixed: true);
    if (error is DioException && failure == SyncFailure.certificate) {
      return (text: l10n.tvImportCertificateFailed(error.requestOptions.uri.host), fixed: true);
    }
    if (failure == SyncFailure.timeout) return (text: l10n.errSubscriptionTimeout, fixed: true);
    if (failure != SyncFailure.other && failure != SyncFailure.fileUnreadable) {
      final label = syncFailureLabel(l10n, failure, nodes: rejectedNodesOf(error));
      return (
        text: syncFailureNeedsProvider(failure) ? l10n.tvImportReasonAskProvider(label) : label,
        fixed: false,
      );
    }
    if (error is DioException) return (text: translateSubscriptionError(error), fixed: false);
    final line = firstLineOf(error.toString());
    return line.isEmpty ? null : (text: line, fixed: false);
  }

  /// 上面没有盖着别的路由（例如对话框）。
  bool _uncovered = true;

  /// 盖在上面的对话框关掉了，导入页又是最上面的路由。盖着的时候不抢焦点、也不自动返回，
  /// 所以在结果态时这里补上：焦点交给「完成」「重试」，成功态重新停留一会儿再返回。
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uncovered = ModalRoute.isCurrentOf(context) ?? true;
    if (uncovered == _uncovered) return;
    _uncovered = uncovered;
    if (!uncovered) {
      _popTimer?.cancel();
      return;
    }
    _focusResultAfterFrame();
    if (_phase == _ImportPhase.success) _leaveAfterStay();
  }

  /// 成功态：停留 [_successStay] 后返回，从现在算起。上面盖着对话框时先不计，关掉以后再从头计。
  void _leaveAfterStay() {
    _popTimer?.cancel();
    if (!_uncovered) return;
    _popTimer = Timer(_successStay, _leave);
  }

  /// 成功后回到打开这一页的地方（「完成」和到点自动回去共用）。已经在退出了（按了返回键，
  /// 退出动画还没放完，这一页还挂着）时什么也不做，否则会把下面那一页也退掉。
  void _leave() {
    _popTimer?.cancel();
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _popTimer?.cancel();
    _ticker?.cancel();
    _resultFocus.dispose();
    // 页面退出兜底关停服务（只关本页启动的那一次：新打开的导入页可能已经重新启动了服务）
    _stopOwnService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(context, title: S.of(context).webImport),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.pageX, TvStyle.pageBottom),
          child: switch (_phase) {
            _ImportPhase.idle => Text(
              S.of(context).tvImportPreparing,
              style: TextStyle(fontSize: TvStyle.title, color: AppTone.of(context).mut),
            ),
            _ImportPhase.waiting => _buildWaiting(context),
            _ImportPhase.importing => _buildImporting(context),
            _ImportPhase.success => _buildResult(
              context,
              CsIcons.check,
              S.of(context).webImportSuccess,
              note: _skipped > 0 ? S.of(context).skippedNodesRow(_skipped) : null,
              onDone: _leave,
            ),
            _ImportPhase.failed => _withHelp(
              context,
              _buildResult(
                context,
                CsIcons.syncProblem,
                S.of(context).webImportFailed,
                note: _failureNote,
                noteFixed: _failureNoteFixed,
                onRetry: _retry,
              ),
            ),
            _ImportPhase.timeout => _buildResult(
              context,
              Icons.schedule,
              S.of(context).webImportTimeout,
              onRetry: _retry,
            ),
          },
        ),
      ),
    );
  }

  /// 等待态：左边三步、地址和状态行，右边大二维码（横屏左右排，二维码按可用高度放大）。
  /// 地址是普通文字：电视上没有选中、复制，可选中的文字还会拿到看不见的焦点
  Widget _buildWaiting(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final left = '${_secondsLeft ~/ 60}:${(_secondsLeft % 60).toString().padLeft(2, '0')}';
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 序号：选中色的圆里写数字
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tone.sel, shape: BoxShape.circle),
            child: Text(
              n,
              style: TextStyle(fontSize: TvStyle.body, fontWeight: FontWeight.w800, color: tone.onSel),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: TextStyle(fontSize: TvStyle.title, fontWeight: FontWeight.w700, height: 1.35, color: tone.ink),
              ),
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 二维码边长按可用高度取比例再夹逼，不能写死：TV 的逻辑分辨率差别很大
        final qrSize = (constraints.maxHeight * 0.86).clamp(160.0, 360.0);
        return Row(
          children: [
            Expanded(
              // 字放大、译文较长时左栏可能比可用高度高：整栏按比例缩小，不切掉文字
              child: LayoutBuilder(
                builder: (context, column) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: column.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        step('1', l10n.tvImportStep1),
                        step('2', l10n.tvImportStep2),
                        step('3', l10n.tvImportStep3),
                        const SizedBox(height: 10),
                        Text(
                          l10n.tvImportManual,
                          style: TextStyle(fontSize: TvStyle.body, color: tone.mut),
                        ),
                        const SizedBox(height: 4),
                        // 局域网地址（IP:端口）：扫码失败时在手机浏览器里手敲
                        Text(
                          _url.toString(),
                          key: const ValueKey('tv-import-url'),
                          style: TextStyle(
                            fontSize: TvStyle.pageTitle,
                            fontWeight: FontWeight.w700,
                            color: tone.ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 18),
                        // 状态行：静止的图标，倒计时每秒改一次字（不转圈）
                        Row(
                          children: [
                            Icon(CsIcons.qrCodeScanner, size: 22, color: tone.mut),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                l10n.tvImportWaitingFor(left),
                                style: TextStyle(
                                  fontSize: TvStyle.body,
                                  color: tone.mut,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 40),
            // 纯白方块在深色主题上是刻意的高对比：二维码必须白底黑模块，
            // 跟随主题配色会直接扫不出（详见 QrCodeView 的说明）
            QrCodeView(data: _url.toString(), size: qrSize),
          ],
        );
      },
    );
  }

  /// 导入中：收到手机的提交，订阅还在下载解析
  Widget _buildImporting(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 静止的图标，不转圈
        Icon(CsIcons.download, size: 72, color: tone.sel),
        const SizedBox(height: 20),
        Text(
          S.of(context).webImportImporting,
          style: TextStyle(fontSize: TvStyle.pageTitle, fontWeight: FontWeight.w700, color: tone.ink),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            S.of(context).tvImportImportingNote,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: tone.mut),
          ),
        ),
      ],
    );
  }

  /// 失败态 [result] 的右边放帮助页的二维码：很多电视盒子没有浏览器，用手机看。
  /// 直接放在页面上，不用再按键。没有对应的帮助页时只有 [result]。
  Widget _withHelp(BuildContext context, Widget result) {
    final url = _failureHelp;
    if (url == null) return result;
    final tone = AppTone.of(context);
    // 一行写完，写不下时按比例缩小：不挤二维码，地址也不会从中间折断
    Widget line(String key, String text, TextStyle style) => Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, key: ValueKey(key), style: style),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // 不撑满左边：结果和二维码是一组，一起居中
        Flexible(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: result),
        ),
        const SizedBox(width: 72),
        SizedBox(
          width: 287,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 上一屏同一个位置是提交订阅的二维码：先读到这句话，再看到码
              line(
                'tv-import-help-tip',
                S.of(context).tvScanForHelp,
                TextStyle(fontSize: TvStyle.body, height: 1.4, fontWeight: FontWeight.w700, color: tone.ink),
              ),
              const SizedBox(height: 12),
              // 这几个地址是 33 格的码，加静默区 41 格：每格 7，离得远也扫得出
              QrCodeView(data: url, size: 287),
              const SizedBox(height: 12),
              // 扫不了码时手输：帮助首页，各页都在里面
              line(
                'tv-import-help-address',
                S.of(context).tvOpenForHelp(url.substring('https://'.length, url.indexOf('/help/') + '/help'.length)),
                TextStyle(fontSize: TvStyle.body, height: 1.4, color: tone.mut),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 结果态：图标 + 文案。成功用正文色（绿色在这套配色里只表示延迟快），
  /// 失败用报警红，超时用次要色；[onRetry] 不为空时下面给一个「重试」按钮，
  /// [onDone] 不为空时（成功）写几秒后自动回去，下面给一个「完成」按钮；
  /// 按钮在进入结果态时直接拿到遥控器焦点。[noteFixed]：[note] 是固定的整句，不限行数
  Widget _buildResult(
    BuildContext context,
    IconData icon,
    String label, {
    String? note,
    bool noteFixed = false,
    VoidCallback? onRetry,
    VoidCallback? onDone,
  }) {
    final tone = AppTone.of(context);
    final color = switch (_phase) {
      _ImportPhase.success => tone.ink,
      _ImportPhase.failed => tone.bad,
      _ => tone.mut,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 72, color: color),
        const SizedBox(height: 20),
        // 焦点直接到下面的按钮：结果和原因出现时给读屏播报一次
        Semantics(
          liveRegion: true,
          label: [
            label,
            ?note,
            if (onDone != null) S.of(context).tvImportAutoBack(_successStay.inSeconds),
          ].join(S.of(context).a11ySeparator),
          excludeSemantics: true,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: TvStyle.pageTitle, fontWeight: FontWeight.w700, color: tone.ink),
          ),
        ),
        // 成功页：跳过了节点（其余节点照常能用，所以仍是成功）、几秒后自动回去；失败页：失败的原因。
        // 都在下面补一句小字（失败的原因用正文色）。字号放得很大、放不下时这一段自己滚动，下面的按钮一直露着
        if (note != null || onDone != null) ...[
          const SizedBox(height: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: TvScrollText(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (note != null)
                      Text(
                        note,
                        // 原因里可能带着订阅里的节点名，没有长度限制：太长时截断。
                        // 固定的整句不截断：下一步写在后半句，放不下时滚动看完
                        maxLines: noteFixed ? null : 5,
                        overflow: noteFixed ? null : TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        // 失败的原因是这一屏最要紧的一句，不比旁边二维码的说明弱
                        style: TextStyle(
                          fontSize: TvStyle.body,
                          height: 1.5,
                          color: _phase == _ImportPhase.failed ? tone.ink : tone.mut,
                        ),
                      ),
                    if (note != null && onDone != null) const SizedBox(height: 12),
                    if (onDone != null)
                      Text(
                        S.of(context).tvImportAutoBack(_successStay.inSeconds),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: TvStyle.body, color: tone.mut),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (onDone != null) ...[
          const SizedBox(height: 32),
          TvChip(
            // 不用 autofocus，焦点由 _focusResultAfterFrame 请求（原因见那里的注释）
            focusNode: _resultFocus,
            primary: true,
            onActivate: onDone,
            icon: const Icon(CsIcons.check),
            label: S.of(context).tvImportDone,
          ),
        ],
        if (onRetry != null) ...[
          const SizedBox(height: 32),
          TvChip(
            // 不用 autofocus，焦点由 _focusResultAfterFrame 请求（原因见那里的注释）
            focusNode: _resultFocus,
            primary: true,
            onActivate: onRetry,
            icon: const Icon(CsIcons.refresh),
            label: S.of(context).retry,
          ),
        ],
      ],
    );
  }
}

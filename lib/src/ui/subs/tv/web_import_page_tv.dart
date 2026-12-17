import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 一次 Web 导入的结果：落库后的订阅行，和导入时跳过了几个内核用不了的节点。
typedef WebImportResult = ({ProfileEntry? profile, int skipped});

/// TV 全屏订阅 Web 导入页：临时启动局域网 HTTP 服务，展示二维码与地址，
/// 等待手机扫码打开页面提交订阅链接后导入。
///
/// 状态机：idle（服务启动中）→ waiting（展示 URL）→ success / failed / timeout。
/// 服务超时是内部 stop（无回调），页面自起同长度兜底计时到点转 timeout 态。
///
/// [service] 与 [importProfile] 为可选注入点，仅供测试替换
/// （默认使用全局单例服务与真实 ProfileService 导入，生产行为不变）。
class WebImportPageTv extends StatefulWidget {
  const WebImportPageTv({super.key, this.service, this.importProfile});

  /// 导入 HTTP 服务；null 时使用全局单例 WebImportService.instance
  final WebImportService? service;

  /// 导入实现（订阅链接 + 名称 → 落库后的订阅行和跳过的节点数）；null 时走真实导入链
  final Future<WebImportResult> Function(Uri link, String? name)? importProfile;

  @override
  State<WebImportPageTv> createState() => _WebImportPageTvState();
}

/// 导入流程阶段
enum _ImportPhase { idle, waiting, success, failed, timeout }

class _WebImportPageTvState extends State<WebImportPageTv> {
  /// 与 WebImportService.start 默认超时一致
  static const Duration _timeout = Duration(minutes: 5);

  _ImportPhase _phase = _ImportPhase.idle;
  Uri? _url;

  /// 兜底超时计时（service 内部 stop 无回调，页面到点自行转 timeout）
  Timer? _deadline;

  /// 成功态停留计时（4 秒后返回列表页）
  Timer? _popTimer;

  /// 导入时跳过的节点个数：成功页上写一句「跳过 N 个不能用的节点」。
  int _skipped = 0;

  /// 幂等防护：手机端重复提交时仅处理首个，防止重复导入/弹栈
  bool _submitHandled = false;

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
        final result = await ProfileService().fetchAndParse(
          link: link,
          name: name,
          // 新订阅无按订阅 UA 定制，取全局默认（回退链同 resolveUserAgent）
          userAgent: SettingsStorage().userAgent,
        );
        final newId = await sl<ProfileRepository>().addProfile(
          entry: ProfileEntry(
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
          ),
          configJson: jsonEncode(result.singBox.toJson()),
        );
        return (profile: sl<ProfileRepository>().getProfile(newId), skipped: result.skippedOutbounds.length);
      },
    );
  }

  @override
  void initState() {
    super.initState();
    // start() 前先记录兜底计时（与 service 同 5 分钟）
    _deadline = Timer(_timeout, () {
      if (!mounted) return;
      if (_phase == _ImportPhase.idle || _phase == _ImportPhase.waiting) {
        _service.stop();
        setState(() => _phase = _ImportPhase.timeout);
      }
    });
    _start();
  }

  Future<void> _start() async {
    // bind 失败 3 次或无局域网 IP 时返回 null → 直接失败态
    final url = await _service.start(onSubmit: _onSubmitted);
    if (!mounted) return;
    if (url == null) {
      _deadline?.cancel();
      setState(() => _phase = _ImportPhase.failed);
      return;
    }
    setState(() {
      _url = url;
      _phase = _ImportPhase.waiting;
    });
  }

  Future<void> _onSubmitted(Uri link, String? name) async {
    // 幂等防护：首个有效提交后忽略后续（手机重复提交）
    if (_submitHandled) return;
    _submitHandled = true;
    _deadline?.cancel();
    // 回调内不可先 stop()——stop 的 close(force:true) 会截断尚未
    // 刷出的 200 成功页（手机端会看到 connection reset）。先离开等待态，
    // 导入的网络请求天然有延迟，导入流程完成后再关停服务。
    if (mounted) setState(() => _phase = _ImportPhase.success);
    // notifier 必须在 await 前捕获：导入耗时数秒，期间用户可能已退出页面，
    // ref 随 element 销毁，await 后再 ref.read 会抛 StateError。subsVMProvider
    // 实为 autoDispose（.g.dart 的 isAutoDispose 为 true），捕获的 notifier 在
    // 导入期间仍有效依赖常驻监听保活（由 SubsPageTv 常驻 watch 保活）；
    // riverpod 3.x 下页面退出仅暂停监听、不触发 autoDispose 销毁。
    // ProfileCubit 是 get_it 单例，无页面生命周期绑定，可安全跨 await 使用。
    final subsNotifier = sl<SubsCubit>();
    final profileCubit = sl<ProfileCubit>();
    // 首启闭环：导入前无任何订阅时自动「设为当前」（镜像 add_subscription_vm
    // 的 saveSubscription 尾部三行），首页大开关与代理页导入后立即可用
    final hadProfile = profileCubit.state.profileId > 0;
    try {
      final (:profile, :skipped) = await _importProfileImpl(link, name);
      if (mounted && skipped > 0) setState(() => _skipped = skipped);
      subsNotifier.reload();
      if (!hadProfile && profile != null) {
        await profileCubit.select(profile.id);
      }
      if (!mounted) return; // 已退出页面：dispose 已 stop 服务，无需后续 UI 流程
      // 导入流程完成后再关停服务，加 300ms 刷盘保险
      await _service.stop();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      // 成功态停留 4 秒后返回列表页
      _popTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (e) {
      if (mounted) setState(() => _phase = _ImportPhase.failed);
      // DioException 统一翻译为用户可读提示（同 subscription_item_vm）
      SnackBarUtil.showError(e is DioException ? translateSubscriptionError(e) : e.toString());
      // 对齐成功路径的 flush 边距：importProfile 瞬时失败（如 file:// 目标
      // 缺失）时 force close 同样会截断手机端尚未刷出的 200 成功页
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _service.stop();
    }
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _popTimer?.cancel();
    // 页面退出兜底关停服务（stop 幂等，已关停时无副作用）
    _service.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).webImport)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: switch (_phase) {
            _ImportPhase.idle => const CircularProgressIndicator(),
            _ImportPhase.waiting => _buildWaiting(context),
            _ImportPhase.success => _buildResult(
              context,
              Icons.check_circle,
              S.of(context).webImportSuccess,
              note: _skipped > 0 ? S.of(context).skippedNodesRow(_skipped) : null,
            ),
            _ImportPhase.failed => _buildResult(
              context,
              Icons.error_outline,
              S.of(context).webImportFailed,
            ),
            _ImportPhase.timeout => _buildResult(
              context,
              Icons.schedule,
              S.of(context).webImportTimeout,
            ),
          },
        ),
      ),
    );
  }

  /// 等待态：提示文案 + 二维码 + 大号地址（可选中复制）+ 等待指示
  Widget _buildWaiting(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 二维码边长按可用高度取比例再夹逼，不能写死：TV 的逻辑分辨率差别很大
        // （1080p 在 DPR 1.0 下高 1080、DPR 2.0 下只有 540），按比例才能在
        // 大屏上够大、又不把小屏的 Column 撑到 RenderFlex 溢出
        final qrSize = (constraints.maxHeight * 0.40).clamp(140.0, 420.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              S.of(context).webImportTip,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            // 纯白方块在深色主题上是刻意的高对比：二维码必须白底黑模块，
            // 跟随主题配色会直接扫不出（详见 QrCodeView 的说明）
            QrCodeView(data: _url.toString(), size: qrSize),
            const SizedBox(height: 24),
            // 局域网地址（IP:端口）较短；SelectableText 作为扫码失败时的手动兜底
            SelectableText(
              _url.toString(),
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(S.of(context).webImportWaiting, style: Theme.of(context).textTheme.titleMedium),
          ],
        );
      },
    );
  }

  /// 结果态：大图标 + 文案（success 绿色，failed/timeout 用主题色）
  Widget _buildResult(BuildContext context, IconData icon, String label, {String? note}) {
    final color = _phase == _ImportPhase.success
        ? Colors.green
        : Theme.of(context).colorScheme.error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 96, color: color),
        const SizedBox(height: 24),
        Text(label, style: Theme.of(context).textTheme.headlineMedium),
        // 跳过了节点：其余节点照常能用，所以仍是成功，只在下面补一句次要色的小字
        if (note != null) ...[
          const SizedBox(height: 12),
          Text(
            note,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

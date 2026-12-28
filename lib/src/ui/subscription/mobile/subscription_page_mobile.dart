import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/ui/widgets/content_swap.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/failure_help.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'dart:async' show Timer;
import 'dart:io' as io;

import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/input_formatter.dart';
import 'package:clash_sing_app/src/utils/problem_text.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';
import 'package:file_picker/file_picker.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';

class SubscriptionPageMobile extends StatefulWidget {
  final int? profileId;

  /// 是不是从订阅页进来的：是的话，保存后触发的那一次更新失败时不弹提示条
  /// （回到订阅页，条目里有一行「更新失败：原因」）。
  final bool fromSubscriptionsPage;
  const SubscriptionPageMobile({
    required this.profileId,
    this.fromSubscriptionsPage = false,
    this.focusCertificate = false,
    this.importLink,
    super.key,
  });

  /// 打开后滚到「允许不安全连接」那一节。
  final bool focusCertificate;

  /// 添加时预先填进链接和名称（订阅面板的一键导入）。只是填好，保存仍由用户点。
  final ImportLink? importLink;
  @override
  State<SubscriptionPageMobile> createState() => _SubscriptionPageMobileState();
}

class _SubscriptionPageMobileState extends State<SubscriptionPageMobile>
    with CloseOwnRouteWhenShown<SubscriptionPageMobile> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _controllerName = TextEditingController();
  final TextEditingController _controllerSubscriptionLink =
      TextEditingController();
  final TextEditingController _controllerInterval = TextEditingController(
    text: '1440',
  );

  /// 按订阅个性化：UA / 测速 URL（仅编辑模式使用，空 = 跟随全局）
  final TextEditingController _controllerUserAgent = TextEditingController();
  final TextEditingController _controllerTestUrl = TextEditingController();

  /// 是否显示扫码标 UI
  bool showScanner = false;
  ProfileEntry? _profile;

  /// 编辑行是否本地文件订阅（file URI）：禁用链接 / 间隔编辑等 local 专属交互。
  /// 与旧 `typed.type == ProfileType.local` 同判据——url 以 file 协议开头。
  bool get _isLocalFileSub =>
      _profile != null &&
      ProfileService.parseSubscribeLink(_profile!.url).isScheme('file');

  /// 链接框当前内容是否本地文件地址。每次输入都会在 build 里求值，
  /// 内容还解析不了（没写完，或粘贴进来的不是链接）时按「不是」处理，不抛异常。
  bool get _linkIsLocalFile {
    try {
      return ProfileService.parseSubscribeLink(
        _controllerSubscriptionLink.text,
      ).isScheme('file');
    } catch (_) {
      // 不能只 catch FormatException：盘符 / UNC 开头的输入走 Uri.file，
      // 路径里的非法字符抛 ArgumentError（Error 子类），同样要在构建期兜住
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.profileId != null) {
      // 仓库同步读：启动链已 await ready，读到的即最新行
      _profile = sl<ProfileRepository>().getProfile(widget.profileId!);
    }
    if (_profile != null) {
      _controllerName.text = _profile!.name;
      _controllerInterval.text = _profile!.autoUpdateInterval?.toString() ?? '';
      _controllerSubscriptionLink.text = _profile!.url;
      _controllerUserAgent.text = _profile!.userAgent ?? '';
      _controllerTestUrl.text = _profile!.testUrl ?? '';
      // 个性化三字段进 Cubit 状态（allowInsecure 非表单控件，须显式初始化）
      context.read<AddSubscriptionCubit>().initPersonalization(_profile!);
      // 设过的东西不藏起来；为证书来的也直接展开
      _advancedOpen =
          widget.focusCertificate ||
          (_profile!.userAgent ?? '').isNotEmpty ||
          (_profile!.testUrl ?? '').isNotEmpty ||
          _profile!.allowInsecure != null;
    } else if (widget.importLink case final link?) {
      _controllerSubscriptionLink.text = link.url;
      _controllerName.text = link.name ?? '';
    }

    _controllerInterval.addListener(() {
      if (_controllerInterval.text == '0') {
        _controllerInterval.text = '';
      }
      // 改了数字：没通过校验的那一句（和红框）到此为止
      if (_controllerInterval.text != _failedInterval) _intervalInvalid.value = false;
      setState(() {});
    });
    _linkForChoice = _controllerSubscriptionLink.text.trim();
    _controllerSubscriptionLink.addListener(() {
      // 添加时换了链接（手打、粘贴、扫码、选文件都走这里；只是前后多了空白不算）：
      // 「允许不安全连接」回到跟随全局。那个选择是为上一个站做的，不能带到另一个站去——
      // 三格留着（见 [_certOffered]），要的话再选一次。
      final link = _controllerSubscriptionLink.text.trim();
      if (link != _linkForChoice) {
        _linkForChoice = link;
        if (_profile == null) {
          final cubit = context.read<AddSubscriptionCubit>();
          if (cubit.state.allowInsecure != null) cubit.updateAllowInsecure(null);
        }
      }
      // 改了链接：上一次保存时的那一句（和红框）到此为止
      if ((_saveFailed || _linkError != null) && _controllerSubscriptionLink.text != _failedLink) {
        _saveFailed = false;
        _linkError = null;
        _linkInvalid.value = false;
      }
      setState(() {});
    });
    // 这几栏改了也要重建：返回时要不要先问一句，看的是「有没有没保存的修改」
    for (final c in [_controllerName, _controllerUserAgent, _controllerTestUrl]) {
      c.addListener(() => setState(() {}));
    }
    _initial = _snapshot();
    if (widget.focusCertificate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _certificateKey.currentContext;
        if (!mounted || target == null) return;
        Scrollable.ensureVisible(
          target,
          alignment: 0.1,
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.open,
          curve: Motion.slide,
        );
      });
    }
  }

  /// 「允许不安全连接」那一节的小标题：从失败行的「证书设置」进来时滚到这里。
  final _certificateKey = GlobalKey();

  /// 打开这一页时各栏的内容：用来判断有没有没保存的修改。
  late final List<String> _initial;

  /// 「更新周期」在 [_snapshot] 里的位置。
  static const _intervalSlot = 2;

  List<String> _snapshot() => [
    _controllerName.text,
    _controllerSubscriptionLink.text,
    _controllerInterval.text,
    _controllerUserAgent.text,
    _controllerTestUrl.text,
  ];

  /// 有没有没保存的修改（添加时：填了东西还没保存也算）。
  ///
  /// - 两头的空白不算：保存时本来就会去掉。
  /// - 添加时不看「更新周期」：那一栏不在页面上（选过文件它会被清空，人没有动过它）。
  bool _dirty(AddSubscriptionState state) {
    final now = _snapshot();
    for (var i = 0; i < now.length; i++) {
      if (_profile == null && i == _intervalSlot) continue;
      if (now[i].trim() != _initial[i].trim()) return true;
    }
    return _profile != null && state.allowInsecure != _profile!.allowInsecure;
  }

  /// 正在保存（从点下「保存」到结果回来）。这期间按返回不问「放弃添加？」「放弃修改？」。
  bool _saving = false;

  /// 取消正在进行的添加保存：不再转圈，留在这一页，链接留着；上一次失败的那一句也撤掉，
  /// 免得被当成这一次的结果。迟到的下载结果由 cubit 丢掉。
  ///
  /// 下载已经回来、正在写库时取消不了：说一句「正在保存」，等它保存完关页。
  void _cancelSave(AddSubscriptionCubit cubit) {
    if (!cubit.cancelSave()) {
      SnackBarUtil.show(S.of(context).a11ySaving);
      return;
    }
    _linkInvalid.value = false;
    setState(() {
      _saving = false;
      _saveFailed = false;
    });
  }

  /// 有没保存的修改时返回：先问一句。
  Future<void> _confirmLeave() async {
    final l10n = S.of(context);
    final adding = widget.profileId == null;
    final leave = await showConfirmSheet(
      context,
      title: adding ? l10n.discardAddTitle : l10n.discardChangesTitle,
      message: adding ? l10n.discardAddMessage : l10n.discardChangesMessage,
      confirmLabel: l10n.discard,
      cancelLabel: l10n.keepEditing,
      destructive: true,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddSubscriptionCubit>();
    final state = context.watch<AddSubscriptionCubit>().state;
    return Stack(
      children: [
        PopScope(
          // 没有修改：直接返回（系统的预测性返回照常）。有修改：先问一句
          // 正在保存：不放行。保存期间把表单改回原样也不行，结果回来时这一页得还在
          // 已经保存、等着关页：也不放行。这时 pop 这一页会连带删掉路由表里刚打开、还没画出来的页
          canPop: !_dirty(state) && !_saving && !state.isLoading && !closingOwnRoute,
          onPopInvokedWithResult: (didPop, result) {
            // 扫码层开着时，返回是关扫码层（它自己管）。已经保存、等着关页时不问
            if (didPop || showScanner || closingOwnRoute) return;
            // 添加时正在下载（盖着转圈）：返回就是取消这次保存，留在这一页
            if (state.isLoading) {
              _cancelSave(cubit);
              return;
            }
            // 编辑时正在写库：不问。问了也没有意义——结果马上回来，成功就关掉这一页。
            // 但要说一句，按了返回没有任何反应会以为卡住了
            if (_saving) {
              SnackBarUtil.show(S.of(context).a11ySaving);
              return;
            }
            _confirmLeave();
          },
          child: _buildForm(state, cubit),
        ),
        showScanner
            ? PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, result) {
                  showScanner = false;
                  setState(() {});
                },
                // 相机画面铺满整屏。上面要有看得见的出口和一句说明：
                // 只靠系统返回退出的话，用手势导航的人会以为卡住了
                // Material 提供文字的默认样式（少了它文字下面会出现黄色下划线）
                // 读屏：扫码层打开时，后面的表单读不到（那里的「返回」会退出整页）
                child: BlockSemantics(
                child: Material(
                  color: Colors.black,
                  child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      tapToFocus: true,
                      onDetect: (barcodes) {
                        if (barcodes.barcodes.isNotEmpty) {
                          _controllerSubscriptionLink.text =
                              barcodes.barcodes.first.displayValue ?? '';
                        }
                        showScanner = false;
                        setState(() {});
                      },
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                RoundIconButton(
                                  key: const ValueKey('close-scanner'),
                                  icon: CsIcons.arrowBack,
                                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                                  color: const Color(0x99000000),
                                  iconColor: Colors.white,
                                  onTap: () => setState(() => showScanner = false),
                                ),
                                const SizedBox(width: 8),
                                // 相机画面可能很亮：标题和底部说明一样垫一块深色底
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: const ShapeDecoration(
                                    shape: StadiumBorder(),
                                    color: Color(0x99000000),
                                  ),
                                  child: Text(
                                    S.of(context).scanQRCode,
                                    style: const TextStyle(
                                      fontSize: AppType.s16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                decoration: const ShapeDecoration(
                                  shape: StadiumBorder(),
                                  color: Color(0x99000000),
                                ),
                                child: Text(
                                  S.of(context).scanHint,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  ),
                ),
                ),
              )
            : SizedBox.shrink(),
        // 加载遮罩条件渲染（而非 Offstage 隐藏）：Offstage 里的进度指示器
        // 仍会持续动画（ticker 不因不可见而停），widget 测试 pumpAndSettle
        // 永不落定，非加载期也无谓地排帧
        state.isLoading
            // 读屏：遮罩出现时读「正在保存」，后面的表单读不到；遮罩自己不是一颗没名字的按钮
            // 铺在表单上面，自己不占地方：对话框的高度由表单定
            ? Positioned.fill(child: BlockSemantics(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: S.of(context).a11ySaving,
                  child: GestureDetector(
                    excludeFromSemantics: true,
                    onTap: () {},
                    child: Container(
                      color: Theme.of(context).colorScheme.surface
                          .withValues(alpha: 0.5),
                      alignment: Alignment.center,
                      // 服务器不回应时要等到超时（二十来秒）：给一个看得见的出口，返回键也能取消
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          TextButton(
                            key: const ValueKey('cancel-save'),
                            onPressed: () => _cancelSave(cubit),
                            child: Text(S.of(context).cancel),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ))
            : const SizedBox.shrink(),
      ],
    );
  }

  /// 保存时没通过校验：响一次，那一块抖一下。
  final _shakeLink = ValueNotifier<int>(0);
  final _shakeInterval = ValueNotifier<int>(0);

  /// 链接、更新周期这两栏，连同各自下面的那一句。
  final _linkBox = GlobalKey();
  final _intervalBox = GlobalKey();

  /// 出错的那一栏可能滚到了屏幕外面，或者下面那一句露不全：滚到看得见。
  void _reveal(GlobalKey box) {
    final context = box.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
      curve: Motion.slide,
    );
    _revealing?.cancel();
    _revealing = revealAfterExpand(context);
  }

  Timer? _revealing;

  /// 保存前看看链接和更新周期填得对不对。不对的那一栏是红框，抖一下，原因写在它的下面，
  /// 留到改了那一栏为止。
  bool _check(AddSubscriptionCubit cubit) {
    final l10n = S.of(context);
    final link = cubit.validateLink(
      _controllerSubscriptionLink.text,
      l10n.pleaseEnterSubscriptionLink,
      l10n.notALinkHint,
    );
    // 添加时「更新周期」那一栏不在页面上
    final interval = _profile == null ? null : cubit.validateInterval(_controllerInterval.text, l10n.updateIntervalError);
    // 改了内容，更新周期的那一句就收起了：在不在页面上，看这一次改写之前的值
    final intervalShown = _intervalInvalid.value;
    _linkInvalid.value = link != null;
    _intervalInvalid.value = interval != null;
    if (link == null && interval == null) return true;
    // 那一句已经在页面上（内容没改又点了一次，或者输入时就提醒了「这不像订阅链接」）：
    // 不会再自己播报，替读屏说一遍
    final (said, shown) = link != null
        ? (link, link == _linkError || !looksLikeSubscriptionLink(_controllerSubscriptionLink.text))
        : (interval!, intervalShown);
    if (shown) SemanticsService.sendAnnouncement(View.of(context), said, Directionality.of(context));
    setState(() {
      _linkError = link;
      if (link != null) {
        _saveFailed = false;
        _failedLink = _controllerSubscriptionLink.text;
      }
      if (interval != null) {
        _intervalNote = interval;
        _failedInterval = _controllerInterval.text;
      }
    });
    if (link != null) _shakeLink.value++;
    if (interval != null) _shakeInterval.value++;
    _reveal(link != null ? _linkBox : _intervalBox);
    return false;
  }

  Future<void> _save(AddSubscriptionCubit cubit) async {
    // 上一次保存还没回来：不接第二次（编辑保存没有遮罩，按钮可以连点）。
    // 已经保存成功、等着关页：也不接（关页要等一帧，盖着另一页时等它关掉）
    if (_saving || closingOwnRoute) return;
    // 光标下面的手柄浮在输入框外面，会盖住接下来写在那里的那一句：先收起，焦点不动
    FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>()?.hideToolbar();
    if (!_check(cubit)) return;
    _formKey.currentState?.save();
    // 再保存一次：上一次失败的那一行原样留着，结果回来再更新（先收起再展开，页面会跳一下）
    // 添加时「更新周期」那一栏不在页面上，表单的保存走不到它：按链接算
    // （本地文件不自动更新，其余每天一次）。不读那个看不见的输入框：选过文件再换成网址时
    // 它是空的，订阅会被悄悄存成「不自动更新」
    if (_profile == null) cubit.updateInterval(defaultUpdateIntervalFor(_controllerSubscriptionLink.text));
    // 保存之前一个订阅都没有：这是第一个
    final first = _profile == null && sl<ProfileRepository>().getProfiles().isEmpty;
    // 「右下角的电源键」只在手机的主框架里成立（鼠标操作的平台上窗口再窄也是带侧栏的桌面框架）
    final onPhone = ResponsiveLayout.isMobile(context) && !TvDetectService.instance.isTv && !isDesktopPlatform;
    final l10n = S.of(context);
    // 这一次保存的是哪个链接。添加时失败是这个链接的失败：结果回来时输入框里已经是别的
    // 链接，就不写（改了链接本来也会撤掉这一行）
    // 按保存时用的口径比（去掉首尾空白）：只多打了一个空格不算换了链接
    final submitted = _controllerSubscriptionLink.text.trim();
    bool stale() => _profile == null && _controllerSubscriptionLink.text.trim() != submitted;
    setState(() => _saving = true);
    try {
      final SaveResult saveResult;
      if (_profile != null) {
        saveResult = await cubit.updateProfile(_profile!, toast: !widget.fromSubscriptionsPage);
      } else {
        saveResult = await cubit.saveSubscription();
      }
      // 取消了：页面已经回到能编辑的样子，什么都不写
      if (saveResult.cancelled) return;
      if (mounted) {
        if (saveResult.isSuccess) {
          // 关掉的是这一页自己：保存期间上面要是盖了面板，连它一起关；盖的是另一页就等它关掉再关
          closeOwnRouteWhenShown(
            onClosed: first
                ? () {
                    // 第一个订阅加好了：下一步是连接。说一句，并让电源键鼓一下（等底部栏回来再鼓）。
                    // 这一页关掉以后再说：盖着另一页时，提示和电源键都看不见
                    // 鼠标操作的平台：把下一步说出来
                    SnackBarUtil.show(
                      onPhone
                          ? l10n.addedTapPower
                          : isDesktopPlatform
                          ? l10n.subscriptionAddedNext
                          : l10n.subscriptionAdded,
                    );
                    Future<void>.delayed(const Duration(milliseconds: 450), powerNudge.fire);
                  }
                : null,
          );
        } else if (!stale()) {
          // 失败：原因按类别写中文，写在链接输入框下面并留着（原文已进日志）。
          // 不弹提示条：页面上已经有了，提示条几秒就走，人还来不及看
          _showSaveFailure(
            saveResult.failure,
            detail: saveResult.errorMsg,
            nodes: saveResult.nodes,
            statusCode: saveResult.statusCode,
          );
        }
      }
    } catch (e) {
      // 保存异常兜底（仓库/配置文件写失败等）：同样写在页面上，停留本页
      AppLogger.w('保存订阅失败', tag: 'SubscriptionPage', error: e);
      if (mounted && !stale()) _showSaveFailure(classifySyncFailure(e), detail: e.toString(), nodes: rejectedNodesOf(e));
    } finally {
      mounted ? setState(() => _saving = false) : _saving = false;
    }
  }

  /// 鼠标操作的平台上表单的排法：每个输入框是单独的一条，一行那么高，小圆角（和列表行同一个），
  /// 标签写在它上面；不拼成一组大圆角的块。
  static BorderRadius get _deskRadius => PointerDensity.rowRadius;

  /// 输入框是一块拼块：面板底色、没有描边，小字标签在框里面；圆角按它在这一组里的位置给。
  /// 鼠标操作的平台：标签不在框里（由 [_framed] 写在上面），框是一行高。
  InputDecoration _deco(BorderRadius radius, {required String label, String? hint, String? suffix}) {
    final tone = AppTone.of(context);
    if (isDesktopPlatform) {
      final shape = UnderlineInputBorder(borderRadius: _deskRadius, borderSide: BorderSide.none);
      return InputDecoration(
        filled: true,
        fillColor: DesktopLook.fill(tone),
        isDense: true,
        hintText: hint,
        hintStyle: DesktopLook.fieldHint(tone),
        suffixText: suffix,
        // 框的高度由前面这块空白撑起来（只写 constraints 的话底色不跟着高）；字从它后面 4 开始
        prefixIcon: const SizedBox.shrink(),
        prefixIconConstraints: BoxConstraints.tightFor(
          width: DesktopLook.textIndent - 4,
          height: deskExtent(context, PointerDensity.control),
        ),
        contentPadding: const EdgeInsets.fromLTRB(0, 7, DesktopLook.textIndent - 4, 7),
        border: shape,
        enabledBorder: shape,
        disabledBorder: shape,
        focusedBorder: shape,
        errorBorder: shape,
        focusedErrorBorder: shape,
      );
    }
    // 这个边框只用来给底色定圆角，不画线。聚焦和出错的框由外面的 FieldFrame 画
    final shape = UnderlineInputBorder(borderRadius: radius, borderSide: BorderSide.none);
    return InputDecoration(
      filled: true,
      fillColor: tone.card,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelText: label,
      labelStyle: TextStyle(fontSize: 14, color: tone.mut),
      hintText: hint,
      hintStyle: TextStyle(fontSize: 14, color: tone.mut),
      suffixText: suffix,
      contentPadding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
      border: shape,
      enabledBorder: shape,
      disabledBorder: shape,
      focusedBorder: shape,
      errorBorder: shape,
      focusedErrorBorder: shape,
    );
  }

  /// 保存失败了：原因写在链接输入框下面，留到改了链接或再保存一次为止。
  bool _saveFailed = false;
  SyncFailure? _saveFailure;

  /// 添加时保存遇到过证书问题：在失败那一行下面给出这个订阅的「允许不安全连接」。给出以后
  /// 留着（改了链接、失败那一行撤掉了也留着）：三格不跟着消失，但选择回到「跟随全局」。
  bool _certOffered = false;

  /// 鼠标操作的平台上「覆盖订阅的默认值」那一节是不是展开着。
  bool _advancedOpen = false;

  /// 默认 User-Agent（设置页显示的那个值，由根部的全局设置异步取到）。还没取到或没挂全局设置时为 null。
  String? _defaultUserAgent(BuildContext context) {
    final ua = context.select<GlobalSettingsCubit?, String?>((c) => c?.state.defaultUserAgent);
    return ua == null || ua.isEmpty ? null : ua;
  }

  /// 「允许不安全连接」的选择是对着哪个链接做的（去掉首尾空白）。
  String _linkForChoice = '';

  /// 失败的原文：只在原因不明时用它的第一行（见 `saveFailedText`）。
  String? _saveFailureDetail;

  /// 保存失败、或者没通过校验的是哪个链接：链接还是它，那一句就留着。
  String _failedLink = '';

  /// 「节点不能用、配置离不开它」时是哪几个节点（见 `rejectedNodesOf`）。
  List<String> _saveFailureNodes = const [];

  /// 服务器回的错误状态码（见 `saveFailedText`）。
  int? _saveFailureStatus;

  void _showSaveFailure(SyncFailure? failure, {String? detail, List<String> nodes = const [], int? statusCode}) {
    // 单个节点的链接没改又保存一次：没有下载，不出「正在保存」的遮罩，那一句一直在页面上，
    // 不会再自己播报，替读屏说一遍。有遮罩的失败，遮罩撤掉时那一句会自己播报
    if (_saveFailed && failure == SyncFailure.nodeLink) {
      SemanticsService.sendAnnouncement(View.of(context), _linkNote, Directionality.of(context));
    }
    setState(() {
      _saveFailed = true;
      _saveFailure = failure;
      _saveFailureNodes = nodes;
      _saveFailureStatus = statusCode;
      if (_profile == null && failure == SyncFailure.certificate) _certOffered = true;
      _saveFailureDetail = detail;
      _failedLink = _controllerSubscriptionLink.text;
    });
    // 添加时失败多半是链接的问题：链接那一块标红。编辑时的失败是写库、写配置文件出错，
    // 和链接无关：只写那一行，不标红
    if (_profile == null) _linkInvalid.value = true;
    // 手打链接后保存的：小屏上键盘会挡住说明下面的动作。只收键盘，焦点留在输入框里
    if (!isDesktopPlatform) SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    _reveal(_linkBox);
  }

  /// 链接、更新周期这两个框有校验（见 [_check]）：没过时记在这里，框变红。
  final _linkInvalid = ValueNotifier(false);
  final _intervalInvalid = ValueNotifier(false);

  /// 链接没通过校验的原因；没有时为 null。
  String? _linkError;

  /// 更新周期没通过校验的原因（收起的那一小段时间里继续写它），和当时填的内容。
  String _intervalNote = '';
  String _failedInterval = '';

  /// 输入框下面的那一句，左边和框里的字对齐：输入框的内边距，加上描边样式在框里多留的 4。
  static double get _noteLeft => isDesktopPlatform ? DesktopLook.textIndent : 22;

  Widget _note(String text, {Key? key}) => Semantics(
    key: key,
    // 出现时给读屏播报一次
    liveRegion: true,
    child: Text(
      text,
      style: TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w700, color: AppTone.of(context).bad),
    ),
  );

  /// 输入框外面的那一圈：聚焦是深蓝框，[invalid] 为真时是红框。圆角和输入框这一块的一致。
  /// 鼠标操作的平台：[label] 写在框的上面。
  Widget _framed(BorderRadius radius, Widget field, {ValueNotifier<bool>? invalid, bool alsoInvalid = false, String? label}) {
    final r = isDesktopPlatform ? _deskRadius : radius;
    final framed = invalid == null
        ? FieldFrame(radius: r, child: field)
        : ValueListenableBuilder<bool>(
            valueListenable: invalid,
            builder: (context, bad, child) => FieldFrame(radius: r, error: bad || alsoInvalid, child: child!),
            child: field,
          );
    if (!isDesktopPlatform || label == null) return framed;
    // 标签在框的外面：和输入框并成一个读屏节点，输入框的名称里才有它（框里填了字、占位文字
    // 不在了也一样）
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(label, style: _deskLabel(AppTone.of(context))),
          ),
          framed,
        ],
      ),
    );
  }

  /// 更新周期的分钟数能整除成天或小时时的换算（「= 1 天」「= 6 小时」），不用自己心算；
  /// 除不尽时为 null。
  static String? _intervalInLargerUnit(S l10n, String text) {
    final minutes = int.tryParse(text);
    if (minutes == null || minutes <= 0) return null;
    if (minutes % 1440 == 0) return l10n.intervalInDays(minutes ~/ 1440);
    if (minutes % 60 == 0) return l10n.intervalInHours(minutes ~/ 60);
    return null;
  }

  /// 输入框之间隔多少。鼠标操作的平台上每个框是单独的一条，隔开一些。
  static SizedBox get _fieldGap => SizedBox(height: isDesktopPlatform ? 14 : Tiles.gap);

  /// 输入框里的字。鼠标操作的平台上用常规字重，和规则页、设置页的输入框一样（Windows 的微软雅黑 UI
  /// 没有半粗，w600 会画成粗体）。
  TextStyle get _text => isDesktopPlatform
      ? DesktopLook.fieldText(AppTone.of(context))
      : const TextStyle(fontSize: 14, fontWeight: FontWeight.w600);

  /// 鼠标操作的平台上框比一行字高（和别的页的输入框一样高）：字在框的中间。
  static TextAlignVertical? get _textAlign => isDesktopPlatform ? TextAlignVertical.center : null;

  /// 鼠标操作的平台上的小标签：输入框上面的标签（见 [_framed]）和「允许不安全连接」那一栏的标签共用。
  static TextStyle _deskLabel(AppTone tone) => TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: tone.mut);

  /// 鼠标操作的平台：平时没有底的按钮往左挪出它的内边距 [pad]，字和上下的标签、输入框在一条竖线上。
  static Widget _hang(double pad, Widget child) =>
      isDesktopPlatform ? Transform.translate(offset: Offset(-pad, 0), child: child) : child;

  /// 一排动作里的一格：手机上各占一份宽度；鼠标操作的平台上按内容的宽度，靠左排。
  static Widget _slot({required Widget child}) => isDesktopPlatform ? child : Expanded(child: child);

  Widget _action(BorderRadius radius, IconData? icon, String label, VoidCallback? onTap, {Key? key}) {
    final tone = AppTone.of(context);
    final color = onTap == null ? tone.mut : tone.ink;
    // 鼠标操作的平台：一颗小按钮（平时没有底，鼠标移上去才有），不是半行宽的大块
    if (isDesktopPlatform) {
      return Capsule(
        key: key,
        size: CapsuleSize.header,
        grow: false,
        color: tone.card,
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 6)],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      );
    }
    return Tile(
      key: key,
      radius: radius,
      solid: true,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      onTap: onTap,
      // 三块并排时每块很窄：放不下先整行缩小（有下限），还放不下就图标在上、字在下
      child: FitIconLabel(icon: icon, label: label, color: color),
    );
  }

  /// 把剪贴板里的内容填进订阅链接。订阅链接都是从别处复制来的，长按输入框再点「粘贴」
  /// 是两步，而且不是人人都知道。
  Future<void> _paste() async {
    final l10n = S.of(context);
    String? copied;
    try {
      copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (e, s) {
      // 读不了剪贴板（系统不给、平台通道出错）：当作没有内容
      AppLogger.w('读剪贴板失败', tag: 'SubscriptionPage', error: e, stackTrace: s);
    }
    if (!mounted) return;
    // 「复制问题」复制的那段话不是链接，填进去会冲掉原来的
    if (copied != null && isProblemText(copied)) {
      SnackBarUtil.show(l10n.clipboardHasProblem);
      return;
    }
    // 复制来的常常是「链接 + 换行 + 说明文字」：只取第一段
    final text = pastedLink(copied);
    if (text.isEmpty) {
      SnackBarUtil.show(l10n.clipboardEmpty);
      return;
    }
    _controllerSubscriptionLink.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// 链接下面那句话最近一次写的是什么：收起的那一小段时间里继续写它，不换成别的。
  String _linkNote = '';

  /// 那一行的标识，和文字一起只在打开时更新：收起的途中文字没换，标识也不换。
  Key _linkNoteKey = const ValueKey('save-failure');

  /// 那句话下面「查看解决办法」打开的地址，和文字一起更新；没有对应的帮助页时为 null。
  String? _linkHelpUrl;

  /// 「复制问题」复制的文字，和 [_linkHelpUrl] 一起更新、一起为 null。
  String? _linkProblem;

  Widget _buildForm(AddSubscriptionState state, AddSubscriptionCubit cubit) {
    final l10n = S.of(context);
    final editing = widget.profileId != null;
    // 填的内容明显不是链接（本地文件订阅的链接不能改，不提醒）；开头对、后面解析不了的，点了「保存」才说
    final notLink = !_isLocalFileSub &&
        (!looksLikeSubscriptionLink(_controllerSubscriptionLink.text) || _linkError == l10n.notALinkHint);
    final locale = Localizations.localeOf(context);
    final version = PubspecReader().version;
    if (_saveFailed) {
      final localFile = isLocalFileSubscription(_failedLink.trim());
      _linkNote = saveFailedText(
        l10n,
        _saveFailure,
        detail: _saveFailureDetail,
        nodes: _saveFailureNodes,
        statusCode: _saveFailureStatus,
        localFile: localFile,
      );
      _linkNoteKey = const ValueKey('save-failure');
      // 编辑时的失败是写库、写配置文件出错，帮助页没有写
      _linkHelpUrl = editing
          ? null
          : subscriptionHelpUrl(locale, _saveFailure, link: _failedLink);
      _linkProblem = editing
          ? null
          : subscriptionProblemText(
              locale,
              _saveFailure,
              // 不带节点名。原因不明时页面上带着报错的第一行：是 App 自己写的那一句才照抄，
              // 系统或网络库返回的原文不带
              message: saveFailedText(
                l10n,
                _saveFailure,
                detail: _saveFailureDetail == l10n.errSubscriptionDownloadFailed ? _saveFailureDetail : null,
                statusCode: _saveFailureStatus,
                localFile: localFile,
              ),
              version: version,
              link: _failedLink,
            );
    } else if (notLink) {
      _linkNote = l10n.notALinkHint;
      final link = _controllerSubscriptionLink.text;
      _linkHelpUrl = subscriptionHelpUrl(locale, null, link: link);
      _linkProblem = subscriptionProblemText(locale, null, message: _linkNote, version: version, link: link);
      _linkNoteKey = const ValueKey('not-a-link');
    } else if (_linkError case final error?) {
      _linkNote = error;
      _linkHelpUrl = null;
      _linkProblem = null;
      _linkNoteKey = const ValueKey('link-error');
    }
    final canScan = io.Platform.isAndroid || io.Platform.isIOS;
    const inner = Radius.circular(Tiles.inner);
    const outer = Radius.circular(Tiles.outer);
    const mid = BorderRadius.all(inner);
    const top = BorderRadius.vertical(top: outer, bottom: inner);
    const bottom = BorderRadius.vertical(top: inner, bottom: outer);
    final gap = _fieldGap;
    // 触控的平台：底部整行的「保存」。鼠标操作的平台在 buttonBar 里另有一颗
    final save = PressScale(
      key: _saveKey,
      child: FilledButton(
        key: const ValueKey('save-subscription'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          // 按钮的字样不和主题合并：从主题的这一档改，字体和汉字的回退表才和别处一样
          textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        onPressed: state.isLoading ? null : () => _save(cubit),
        child: CjkLift(text: l10n.save, fontSize: 14, child: Text(l10n.save)),
      ),
    );
    // 平板：屏幕很高、表单很短，按钮钉在最底下会离表单很远。紧跟在表单后面，提示条出现在它下面的
    // 空白里；空白放不下一条提示条、或者表单比屏幕长时回到底栏，提示条会让到底栏上面
    final tablet = !isDesktopPlatform && MediaQuery.sizeOf(context).width >= kDesignMobileBelow;
    final saveInForm = tablet && !_formOverflows;
    // 给提示条留的高度：两行的提示条（13 号字、行高 1.35，上下各 11，见 SnackBarUtil）加 8 的缝。
    // 「保存」在表单后面时加在它下面，在底栏时加在表单末尾：两种排法下「放不放得下」是同一个条件，
    // 不会来回换。取整，免得小数误差让两种排法算出不同的结果
    final toastRoom = tablet ? (MediaQuery.textScalerOf(context).scale(13) * 1.35 * 2 + 22 + 8).ceilToDouble() : 0.0;
    final titleBar = isDesktopPlatform
        // 鼠标操作的平台上这一页是对话框：没有返回箭头，右下角有取消，Esc 也是取消
        ? Padding(
            padding: const EdgeInsets.fromLTRB(DesktopLook.dialogInset, DesktopLook.dialogInset, DesktopLook.dialogInset, 14),
            child: Semantics(
              header: true,
              child: Text(
                editing ? l10n.editSubscription : l10n.addSubscription,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DesktopLook.dialogTitle(AppTone.of(context)),
              ),
            ),
          )
        : Padding(
              padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 6),
              child: PageTitle(
                title: editing ? l10n.editSubscription : l10n.addSubscription,
                leading: RoundIconButton(
                  icon: CsIcons.arrowBack,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            );
    // 保存只有一个入口：底部的整行按钮，拇指够得着。鼠标操作的平台：右下角，旁边是取消
    final buttonBar = MobileContent(shrinkHeight: true, child: SafeArea(
        child: Padding(
          // 宽窗口（桌面）下面没有手势条：多留一点，按钮不贴着窗口的边
          padding: isDesktopPlatform
              ? const EdgeInsets.fromLTRB(DesktopLook.dialogInset, _barTop, DesktopLook.dialogInset, DesktopLook.dialogInset)
              : EdgeInsets.fromLTRB(
                  14,
                  6,
                  14,
                  (MediaQuery.sizeOf(context).width >= kDesignMobileBelow ? 16 : 10) + MediaQuery.viewInsetsOf(context).bottom,
                ),
          child: !isDesktopPlatform
              ? save
              : DesktopPanelActions([
                  DesktopPanelButton(
                    key: const ValueKey('cancel-subscription'),
                    label: l10n.cancel,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  DesktopPanelButton(
                    key: const ValueKey('save-subscription'),
                    // 添加时写「添加」，编辑时写「保存」
                    label: editing ? l10n.save : l10n.add,
                    primary: true,
                    // 链接还空着时不能点（按回车会说明原因）
                    onTap: state.isLoading || (!editing && _controllerSubscriptionLink.text.trim().isEmpty)
                        ? null
                        : () => _save(cubit),
                  ),
                ]),
        ),
      ));
    // 鼠标操作的平台：下面还有内容时下沿渐隐（滚动条平时不显示，被按钮栏切掉的地方看不出还能滚）
    final fields = _fadeEnd(NotificationListener<ScrollMetricsNotification>(
                onNotification: _onFormMetrics,
                child: SingleChildScrollView(
                padding: isDesktopPlatform
                    ? const EdgeInsets.fromLTRB(DesktopLook.dialogInset, 0, DesktopLook.dialogInset, 16)
                    : EdgeInsets.fromLTRB(14, 0, 14, tablet ? 10 + (saveInForm ? 0 : toastRoom) : 16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        key: _linkBox,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Shake(
                        signal: _shakeLink,
                        child: _framed(
                          top,
                          label: l10n.subscriptionLink,
                          invalid: _linkInvalid,
                          // 说明写着「这不像订阅链接」（红字）时框也是红的
                          alsoInvalid: isDesktopPlatform && notLink,
                          TextFormField(
                            contextMenuBuilder: buildFieldMenu,
                            textAlignVertical: _textAlign,
                            // 桌面上填完按回车就保存，不用去点最下面的按钮；保存中再按没有反应。
                            // 手机上不这样：输入法的「完成」键只是收起键盘，不该顺手把表单存了
                            onFieldSubmitted: isDesktopPlatform
                                ? (_) {
                                    if (!state.isLoading) _save(cubit);
                                  }
                                : null,
                        // subscription link
                        key: const ValueKey('subscription-link'),
                        // 鼠标操作的平台上添加订阅是一块对话框：打开就能输入。触控的平台不抢焦点（会弹出键盘）
                        autofocus: isDesktopPlatform && !editing,
                        controller: _controllerSubscriptionLink,
                        enabled: !_isLocalFileSub,
                        // 链接是给机器读的：用 URL 键盘，不做自动更正和联想（会改掉字符）
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: _text,
                        decoration: _deco(
                          top,
                          label: l10n.subscriptionLink,
                          hint: l10n.addSubscriptionLinkHint,
                        ),
                        onSaved: (value) => cubit.updateLink(value!),
                      ),
                        ),
                      ),
                      // 链接下面的一句话：保存失败或没通过校验的原因（留到改了链接或再保存一次）；
                      // 或者填的内容明显不是链接时提醒一句（不拦保存）。几句不同时出现
                      Unfold(
                        open: _saveFailed || notLink || _linkError != null,
                        fade: true,
                        // 已经写着一句、换成另一句：几句的高度不同，下面的几块平滑地让开
                        child: ContentSwap(
                          id: (_linkNoteKey, _linkNote, _linkHelpUrl == null),
                          child: Padding(
                            // 有「查看解决办法」那一行时，它自己带着上下的留白
                            padding: _linkHelpUrl == null
                                ? EdgeInsets.fromLTRB(_noteLeft, 8, 14, 4)
                                : EdgeInsets.only(left: _noteLeft, right: 14),
                            // 靠左，和上面输入框里的字对齐（Unfold 里的内容默认按自己的宽度居中）
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FailureHelp(
                                linkKey: const ValueKey('link-note-help'),
                                copyKey: const ValueKey('link-note-copy'),
                                url: _linkHelpUrl,
                                problem: _linkProblem,
                                color: AppTone.of(context).ink,
                                fill: AppTone.of(context).card,
                                note: _note(_linkNote, key: _linkNoteKey),
                              ),
                            ),
                          ),
                        ),
                      ),
                        ],
                      ),
                      // 添加时证书校验没过：就地给出这个订阅自己的「允许不安全连接」（编辑页在下面的
                      // 个性化一节里）。只影响这一个订阅，不用去开全局的开关
                      if (!editing)
                        Unfold(
                          open: _certOffered,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _certOffered ? _certificateChoice(state, cubit) : const [],
                            ),
                          ),
                        ),
                      gap,
                      _hang(CapsuleSize.header.padding.left, Row(
                        children: [
                          // 编辑时换不了来源：不放一块点不了的「选择文件」
                          if (!editing)
                          _slot(
                            child: _action(
                              mid,
                              CsIcons.folderOpen,
                              l10n.selectFile,
                              // from local file
                              () async {
                                      // Android 上不按扩展名过滤（.yaml 会变灰、点不了，见
                                      // isLocalSubscriptionFileName），选完再判断
                                      final filter = !io.Platform.isAndroid;
                                      PlatformFile? result = await FilePicker.pickFile(
                                        type: filter ? FileType.custom : FileType.any,
                                        allowedExtensions: filter
                                            ? FlutterSingBoxConstants.localSubscriptionFileExtensions
                                            : null,
                                      );
                                      if (result != null && !isLocalSubscriptionFileName(result.name)) {
                                        SnackBarUtil.show(l10n.unsupportedSubscriptionFile);
                                        return;
                                      }
                                      if (result != null) {
                                        final path = result.path!;
                                        _controllerInterval.text = '';
                                        // 归一化为规范 file URI，正确编码 # / 空格 / 中文等字符
                                        _controllerSubscriptionLink.text = Uri.file(path)
                                            .toString();
                                      }
                                    },
                            ),
                          ),
                          if (canScan) ...[
                            if (!editing) const SizedBox(width: Tiles.gap),
                            _slot(
                            child: _action(
                                mid,
                                CsIcons.qrCodeScanner,
                                l10n.scanQRCode,
                                // scan qr code
                                _isLocalFileSub ? null : () => setState(() => showScanner = true),
                              ),
                            ),
                          ],
                          if (!editing || canScan) const SizedBox(width: Tiles.gap),
                          _slot(
                            child: _action(
                              mid,
                              CsIcons.contentPaste,
                              l10n.paste,
                              _isLocalFileSub ? null : _paste,
                              key: const ValueKey('paste-link'),
                            ),
                          ),
                        ],
                      )),
                      gap,
                      _framed(
                        editing ? mid : bottom,
                        label: l10n.subscriptionName,
                        TextFormField(
                          contextMenuBuilder: buildFieldMenu,
                          textAlignVertical: _textAlign,
                          // 桌面上填完按回车就保存，不用去点最下面的按钮；保存中再按没有反应。
                          // 手机上不这样：输入法的「完成」键只是收起键盘，不该顺手把表单存了
                          onFieldSubmitted: isDesktopPlatform
                              ? (_) {
                                  if (!state.isLoading) _save(cubit);
                                }
                              : null,
                        // subscription name
                        key: const ValueKey('subscription-name'),
                        controller: _controllerName,
                        style: _text,
                        // 添加时下面没有「更新周期」，名称是这一组的最后一块
                        decoration: _deco(editing ? mid : bottom, label: l10n.subscriptionName, hint: l10n.optionalInput),
                        onSaved: (value) => cubit.updateName(value),
                      ),
                      ),
                      // 更新周期：添加时不露出来（用默认值，第一次用的人不需要先懂它），编辑时才有
                      if (editing) gap,
                      if (editing)
                      Column(
                        key: _intervalBox,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Shake(signal: _shakeInterval, child: _framed(
                        bottom,
                        label: l10n.updateInterval,
                        invalid: _intervalInvalid,
                        TextFormField(
                        contextMenuBuilder: buildFieldMenu,
                        textAlignVertical: _textAlign,
                        onFieldSubmitted: isDesktopPlatform
                            ? (_) {
                                if (!state.isLoading) _save(cubit);
                              }
                            : null,
                        // update interval
                        key: const ValueKey('subscription-interval'),
                        controller: _controllerInterval,
                        keyboardType: TextInputType.number,
                        inputFormatters: [DigitOnlyFormatter()],
                        readOnly: _linkIsLocalFile,
                        enabled: !_isLocalFileSub,
                        style: _text,
                        decoration: _deco(
                          bottom,
                          label: l10n.updateInterval,
                          hint: l10n.disabled,
                          suffix: _controllerInterval.text.isNotEmpty
                              ? [l10n.minutes, ?_intervalInLargerUnit(l10n, _controllerInterval.text)].join(' ')
                              : null,
                        ),
                        onSaved: (value) => cubit.updateInterval(int.tryParse(value ?? '0')),
                      ),
                      )),
                        ValueListenableBuilder<bool>(
                          valueListenable: _intervalInvalid,
                          builder: (context, bad, _) => Unfold(
                            open: bad,
                            fade: true,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(_noteLeft, 8, 14, 4),
                              child: Align(alignment: AlignmentDirectional.centerStart, child: _note(_intervalNote)),
                            ),
                          ),
                        ),
                        ],
                      ),
                      // 「覆盖订阅的默认值」那一节：仅编辑模式展示（新订阅无行，建立后才可定制）
                      if (editing) _buildPersonalizationSection(state, cubit),
                    ],
                  ),
                ),
                ),
              ));
    if (isDesktopPlatform) return _deskForm(titleBar, fields, buttonBar);
    return Scaffold(
      bottomNavigationBar: saveInForm ? null : buttonBar,
      body: MobileContent(child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            titleBar,
            Flexible(fit: tablet ? FlexFit.loose : FlexFit.tight, child: fields),
            if (saveInForm) SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(14, 6, 14, 16 + toastRoom), child: save)),
          ],
        ),
      )),
    );
  }

  /// 鼠标操作的平台上这一页是一块对话框：标题、输入框、按钮从上往下排，有多少内容就多高；
  /// 窗口放不下时输入框那一段滚动，按钮一直在。
  ///
  /// [Scaffold] 总是占满给它的高度，所以只拿它当提示条出现的地方：透明的一层盖在上面，不接鼠标，
  /// 底下空出按钮那一截，提示条落在按钮上面。
  Widget _deskForm(Widget titleBar, Widget fields, Widget buttonBar) => Stack(
    children: [
      Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [titleBar, Flexible(child: fields), buttonBar],
        ),
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            // 按钮那一截：上 [_barTop]、下 [DesktopLook.dialogInset]，中间是键可点的高度（36，字号大时跟着键长高，和键一样取整）
            bottomNavigationBar: SizedBox(
              height:
                  _barTop +
                  deskExtent(context, PointerDensity.control) +
                  DesktopLook.dialogInset,
            ),
          ),
        ),
      ),
    ],
  );

  /// 鼠标操作的平台：表单和下面那排键之间。
  static const double _barTop = 6;

  /// 平板上「保存」在表单后面和底栏之间换地方时仍是同一颗：焦点和按着的状态不丢。
  final _saveKey = GlobalKey();

  /// 表单（平板上连同给提示条留的高度）比留给它的地方长，要滚。
  bool _formOverflows = false;

  bool _onFormMetrics(ScrollMetricsNotification n) {
    // 输入框自己也会滚（长链接）：只看表单这一层
    if (n.depth != 0) return false;
    final overflows = n.metrics.maxScrollExtent > 0;
    if (overflows != _formOverflows) setState(() => _formOverflows = overflows);
    return false;
  }

  /// 鼠标操作的平台：放不下时滚动条一直显示（不只在滚动、悬停时），下面还有内容时下沿渐隐。
  static Widget _fadeEnd(Widget scrollable) => isDesktopPlatform
      ? BottomFade(
          child: Builder(
            builder: (context) => ScrollbarTheme(
              data: ScrollbarTheme.of(context).copyWith(thumbVisibility: const WidgetStatePropertyAll(true)),
              child: scrollable,
            ),
          ),
        )
      : scrollable;

  /// 这个订阅的「允许不安全连接」：小标题加三格。
  ///
  /// 三态（null 跟随全局 / true 开 / false 关）：三块并排，原地选，不弹下拉菜单。
  /// 选中态由 state.allowInsecure 驱动。编辑页的个性化一节里有它；添加时保存遇到证书问题，
  /// 也在失败那一行下面就地展开它（见 [_certOffered]）。
  List<Widget> _certificateChoice(AddSubscriptionState state, AddSubscriptionCubit cubit) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    return [
      Padding(
        // 鼠标操作的平台：和输入框上面的标签同一个样子、同一个位置（见 [_framed]）
        padding: isDesktopPlatform ? const EdgeInsets.only(bottom: 5) : const EdgeInsets.fromLTRB(6, 6, 6, 6),
        child: Semantics(
          key: _certificateKey,
          header: true,
          child: Text(
            l10n.skipCertificateCheck,
            style: isDesktopPlatform ? _deskLabel(tone) : TextStyle(fontSize: 11, color: tone.mut),
          ),
        ),
      ),
      SlideGrid(
        key: const ValueKey('allow-insecure'),
        count: 3,
        columns: 3,
        itemHeight: pointerExtent(48),
        joinTop: true,
        joinBottom: true,
        selected: state.allowInsecure == null ? 0 : (state.allowInsecure! ? 1 : 2),
        labelOf: (i) => [_followDefault(l10n), l10n.on, l10n.off][i],
        onSelect: (i) => cubit.updateAllowInsecure(i == 0 ? null : i == 1),
        itemBuilder: (context, i, selected) => FitLabel(
          [_followDefault(l10n), l10n.on, l10n.off][i],
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    ];
  }

  /// 空着、用设置页的值时怎么写。桌面的设置页没有「全局设置」这一层，那一组叫「订阅的默认值」：
  /// 桌面上写「跟随默认值」；手机的设置页里有「全局设置」，写「跟随全局」。
  String _followDefault(S l10n) => isDesktopPlatform ? l10n.followDefault : l10n.followGlobalDefault;
  String _followDefaultWith(S l10n, String value) =>
      isDesktopPlatform ? l10n.followDefaultWith(value) : l10n.followGlobalWith(value);

  /// 「覆盖订阅的默认值」区：按订阅覆盖 UA / 测速 URL / 证书校验，空值回退全局。
  Widget _buildPersonalizationSection(
    AddSubscriptionState state,
    AddSubscriptionCubit cubit,
  ) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    const inner = Radius.circular(Tiles.inner);
    const outer = Radius.circular(Tiles.outer);
    const mid = BorderRadius.all(inner);
    final gap = _fieldGap;
    final title = Text(
      l10n.subscriptionPersonalizationTitle,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.mut),
    );
    // 鼠标操作的平台：这一节默认收起，只留一行标题。多数人只改名字和链接；这一节里的东西
    // （User-Agent、测试 URL、证书校验）摊开以后对话框要滚动才看得全。
    // 收起时里面的输入框仍然建着：保存时照常把值交给 cubit
    final open = !isDesktopPlatform || _advancedOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isDesktopPlatform)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _hang(6, Pressable(
                key: const ValueKey('subscription-advanced-toggle'),
                expanded: open,
                focusRadius: PointerDensity.rowRadius,
                onTap: () => setState(() => _advancedOpen = !_advancedOpen),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      title,
                      const SizedBox(width: 2),
                      // 展开时箭头朝上（字体里只有朝下的那一个）
                      RotatedBox(
                        quarterTurns: open ? 2 : 0,
                        child: Icon(CsIcons.expandMore, size: 16, color: tone.mut),
                      ),
                    ],
                  ),
                ),
              )),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
            child: Semantics(header: true, child: title),
          ),
        _grow(Visibility(
          visible: open,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        _framed(
          const BorderRadius.vertical(top: outer, bottom: inner),
          label: l10n.userAgent,
          TextFormField(
          contextMenuBuilder: buildFieldMenu,
          textAlignVertical: _textAlign,
          onFieldSubmitted: isDesktopPlatform
              ? (_) {
                  if (!state.isLoading) _save(cubit);
                }
              : null,
          // per-subscription user agent
          controller: _controllerUserAgent,
          style: _text,
          decoration: _deco(
            const BorderRadius.vertical(top: outer, bottom: inner),
            label: l10n.userAgent,
            // 空输入 = 跟随全局：占位写「跟随全局（当前全局值）」（桌面写「跟随默认值」，见 _followDefault）。全局未设时：桌面上括号里是默认 User-Agent
            // （设置页的框里显示的同一个值，和测试 URL 一个写法），手机上只写「跟随全局」
            hint: switch (SettingsStorage().userAgent ?? (isDesktopPlatform ? _defaultUserAgent(context) : null)) {
              final ua? => _followDefaultWith(l10n, ua),
              null => _followDefault(l10n),
            },
          ),
          onSaved: (value) => cubit.updateUserAgent(value),
        ),
        ),
        gap,
        _framed(
          mid,
          label: l10n.testUrl,
          TextFormField(
          contextMenuBuilder: buildFieldMenu,
          textAlignVertical: _textAlign,
          onFieldSubmitted: isDesktopPlatform
              ? (_) {
                  if (!state.isLoading) _save(cubit);
                }
              : null,
          // per-subscription test url
          controller: _controllerTestUrl,
          style: _text,
          decoration: _deco(
            mid,
            label: l10n.testUrl,
            // 空输入 = 跟随全局：和 User-Agent 一个写法，括号里是当前全局回退值（全局未设则插件默认）
            hint: _followDefaultWith(l10n, SettingsStorage().testUrl ?? FlutterSingBoxConstants.defaultTestUrl),
          ),
          onSaved: (value) => cubit.updateTestUrl(value),
        ),
        ),
        gap,
        ..._certificateChoice(state, cubit),
        gap,
        Tile(
          radius: const BorderRadius.vertical(top: inner, bottom: outer),
          // 顶层子路由（/subscription/:id/append_rules）：本区块仅在编辑模式
          // 可见，profileId 必非空；不可 push shell 内的 /append_rules
          onTap: () => context.push(AppRouter.editSubAppendRulesOf(widget.profileId!)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.subscriptionAppendRules,
                  // 鼠标操作的平台：和设置页的行名一样用常规字重
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isDesktopPlatform ? FontWeight.w400 : FontWeight.w700,
                    color: tone.ink,
                  ),
                ),
              ),
              Icon(CsIcons.chevronRight, size: 20, color: tone.mut),
            ],
          ),
        ),
            ],
          ),
        )),
      ],
    );
  }

  /// 鼠标操作的平台：展开、收起时高度慢慢变，对话框跟着长高、变矮。
  Widget _grow(Widget child) => isDesktopPlatform
      ? AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.select,
          curve: Motion.slide,
          alignment: Alignment.topCenter,
          child: child,
        )
      : child;

  @override
  void dispose() {
    _revealing?.cancel();
    _linkInvalid.dispose();
    _intervalInvalid.dispose();
    _controllerName.dispose();
    _controllerSubscriptionLink.dispose();
    _controllerInterval.dispose();
    _controllerUserAgent.dispose();
    _controllerTestUrl.dispose();
    _shakeLink.dispose();
    _shakeInterval.dispose();
    super.dispose();
  }
}

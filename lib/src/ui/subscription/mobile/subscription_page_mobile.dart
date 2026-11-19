import 'dart:io' as io;

import 'package:flutter/services.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/input_formatter.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';

class SubscriptionPageMobile extends StatefulWidget {
  final int? profileId;
  const SubscriptionPageMobile({required this.profileId, super.key});
  @override
  State<SubscriptionPageMobile> createState() => _SubscriptionPageMobileState();
}

class _SubscriptionPageMobileState extends State<SubscriptionPageMobile> {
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
    }

    _controllerInterval.addListener(() {
      if (_controllerInterval.text == '0') {
        _controllerInterval.text = '';
      }
      setState(() {});
    });
    _controllerSubscriptionLink.addListener(() {
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddSubscriptionCubit>();
    final state = context.watch<AddSubscriptionCubit>().state;
    return Stack(
      children: [
        _buildForm(state, cubit),
        showScanner
            ? PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, result) {
                  showScanner = false;
                  setState(() {});
                },
                child: MobileScanner(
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
              )
            : SizedBox.shrink(),
        // 加载遮罩条件渲染（而非 Offstage 隐藏）：Offstage 里的进度指示器
        // 仍会持续动画（ticker 不因不可见而停），widget 测试 pumpAndSettle
        // 永不落定，非加载期也无谓地排帧
        state.isLoading
            ? GestureDetector(
                onTap: () {},
                child: Container(
                  color: Theme.of(context).colorScheme.surface
                      .withValues(alpha: 0.5),
                  alignment: Alignment.center,
                  child: CircularProgressIndicator(),
                ),
              )
            : const SizedBox.shrink(),
      ],
    );
  }

  /// 校验并保存：新建走导入，编辑走更新。AppBar 图标与页面底部按钮共用。
  Future<void> _submit(AddSubscriptionCubit cubit) async {
    if (_formKey.currentState?.validate() != true) return;
    _formKey.currentState?.save();
    try {
      final SaveResult saveResult;
      if (_profile != null) {
        saveResult = await cubit.updateProfile(_profile!);
      } else {
        saveResult = await cubit.saveSubscription();
      }
      if (mounted) {
        if (saveResult.isSuccess) {
          Navigator.pop(context);
        } else if (saveResult.errorMsg?.isNotEmpty == true) {
          SnackBarUtil.showError(saveResult.errorMsg!);
        }
      }
    } catch (e) {
      // 保存异常兜底（仓库/配置文件写失败等）：提示后停留本页
      if (mounted) SnackBarUtil.showError(e.toString());
    }
  }

  /// 把剪贴板里的文本填进订阅链接输入框；剪贴板为空时不改动已有内容。
  Future<void> _pasteLink() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    // 剪贴板返回前页面可能已经退出，输入框的控制器已销毁
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    _controllerSubscriptionLink.text = text;
  }

  Widget _buildForm(AddSubscriptionState state, AddSubscriptionCubit cubit) {
    return Scaffold(
      appBar: AppBar(
        title: widget.profileId == null
            ? Text(S.of(context).addSubscription)
            : Text(S.of(context).editSubscription),
        actions: [
          IconButton(
            icon: widget.profileId == null
                ? const Icon(Icons.file_download)
                : const Icon(Icons.save),
            tooltip: widget.profileId == null
                ? S.of(context).importSubscription
                : S.of(context).save,
            onPressed: state.isLoading ? null : () => _submit(cubit),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              spacing: 16.0,
              children: [
                TextFormField(
                  // subscription link
                  controller: _controllerSubscriptionLink,
                  enabled: !_isLocalFileSub,
                  // URL 键盘：中文输入法下也输入半角的 : / .
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).subscriptionLink,
                    hintText: S.of(context).addSubscriptionLinkHint,
                    suffixIcon: _isLocalFileSub
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.content_paste),
                            tooltip: S.of(context).paste,
                            onPressed: _pasteLink,
                          ),
                  ),
                  onSaved: (value) => cubit.updateLink(value!),
                  validator: (value) => cubit.validateLink(
                    value,
                    S.of(context).pleaseEnterSubscriptionLink,
                    S.of(context).subscriptionLinkError,
                  ),
                ),
                TextFormField(
                  // subscription name
                  controller: _controllerName,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).subscriptionName,
                    hintText: S.of(context).optionalInput,
                  ),
                  onSaved: (value) => cubit.updateName(value),
                ),
                TextFormField(
                  // update interval
                  controller: _controllerInterval,
                  keyboardType: TextInputType.number,
                  inputFormatters: [DigitOnlyFormatter()],
                  readOnly: _linkIsLocalFile,
                  enabled: !_isLocalFileSub,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).updateInterval,
                    hintText: S.of(context).disabled,
                    suffixText: _controllerInterval.text.isNotEmpty
                        ? S.of(context).minutes
                        : null,
                  ),
                  onSaved: (value) =>
                      cubit.updateInterval(int.tryParse(value ?? '0')),
                  validator: (value) => cubit.validateInterval(
                    value,
                    S.of(context).updateIntervalError,
                  ),
                ),
                ElevatedButton(
                  // from local file
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                  ),
                  onPressed: widget.profileId != null
                      ? null
                      : () async {
                          // 翻译在打开选择器之前取：选完回来不再用 context
                          final l10n = S.of(context);
                          // Android 上不按扩展名过滤（.yaml 会变灰、点不了，见
                          // isLocalSubscriptionFileName），选完再判断
                          final filter = !io.Platform.isAndroid;
                          PlatformFile? result = await FilePicker.pickFile(
                            type: filter ? FileType.custom : FileType.any,
                            allowedExtensions: filter
                                ? FlutterSingBoxConstants
                                      .localSubscriptionFileExtensions
                                : null,
                          );
                          if (result != null &&
                              !isLocalSubscriptionFileName(result.name)) {
                            SnackBarUtil.show(
                              l10n.unsupportedSubscriptionFile,
                            );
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
                  child: Row(
                    children: [
                      Icon(Icons.folder),
                      SizedBox(width: 8.0),
                      Text(S.of(context).selectFile),
                    ],
                  ),
                ),
                if (io.Platform.isAndroid || io.Platform.isIOS)
                  ElevatedButton(
                    // scan qr code
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                    ),
                    onPressed: _isLocalFileSub
                        ? null
                        : () {
                            setState(() {
                              showScanner = true;
                            });
                          },
                    child: Row(
                      children: [
                        Icon(Icons.qr_code),
                        SizedBox(width: 8.0),
                        Text(S.of(context).scanQRCode),
                      ],
                    ),
                  ),
                // 个性化设置区：仅编辑模式展示（新订阅无行，建立后才可定制）
                if (widget.profileId != null) ...[
                  _buildPersonalizationSection(state, cubit),
                ],
                // 带文字的主操作：与 AppBar 右上角的图标是同一个动作
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: state.isLoading ? null : () => _submit(cubit),
                    child: Text(
                      widget.profileId == null
                          ? S.of(context).importSubscription
                          : S.of(context).save,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 「个性化设置」区：按订阅覆盖 UA / 测速 URL / 证书校验，空值回退全局。
  Widget _buildPersonalizationSection(
    AddSubscriptionState state,
    AddSubscriptionCubit cubit,
  ) {
    return Column(
      spacing: 16.0,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          S.of(context).subscriptionPersonalizationTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        TextFormField(
          // per-subscription user agent
          controller: _controllerUserAgent,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            labelText: S.of(context).userAgent,
            // 空输入 = 跟随全局，占位展示当前全局值（未设则提示跟随全局）
            hintText:
                SettingsStorage().userAgent ??
                S.of(context).followGlobalDefault,
          ),
          onSaved: (value) => cubit.updateUserAgent(value),
        ),
        TextFormField(
          // per-subscription test url
          controller: _controllerTestUrl,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            floatingLabelBehavior: FloatingLabelBehavior.always,
            labelText: S.of(context).testUrl,
            // 空输入 = 跟随全局，占位展示当前全局回退值（全局未设则插件默认）
            hintText:
                SettingsStorage().testUrl ??
                FlutterSingBoxConstants.defaultTestUrl,
          ),
          onSaved: (value) => cubit.updateTestUrl(value),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4.0, bottom: 4.0),
              child: Text(
                S.of(context).skipCertificateCheck,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            // 三态（null 跟随全局 / true 开 / false 关）下拉：样式对齐首页
            // 代理组选择（InputDecorator + DropdownButton）。null 直接作为
            // 下拉值表示「跟随全局」，选中态由 state.allowInsecure 驱动
            InputDecorator(
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8.0),
                ),
                contentPadding: EdgeInsets.zero,
              ),
              child: DropdownButton<bool?>(
                isExpanded: true,
                underline: SizedBox(),
                // 默认标题样式（titleMedium）偏粗，改用与表单输入框一致的正文样式
                style: Theme.of(context).textTheme.bodyLarge,
                value: state.allowInsecure,
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Text(S.of(context).followGlobalDefault),
                    ),
                  ),
                  DropdownMenuItem(
                    value: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Text(S.of(context).on),
                    ),
                  ),
                  DropdownMenuItem(
                    value: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Text(S.of(context).off),
                    ),
                  ),
                ],
                onChanged: cubit.updateAllowInsecure,
              ),
            ),
          ],
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(S.of(context).subscriptionAppendRules),
          trailing: const Icon(Icons.chevron_right),
          // 顶层子路由（/subscription/:id/append_rules）：本区块仅在编辑模式
          // 可见，profileId 必非空；不可 push shell 内的 /append_rules
          onTap: () =>
              context.push(AppRouter.editSubAppendRulesOf(widget.profileId!)),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _controllerName.dispose();
    _controllerSubscriptionLink.dispose();
    _controllerInterval.dispose();
    _controllerUserAgent.dispose();
    _controllerTestUrl.dispose();
    super.dispose();
  }
}

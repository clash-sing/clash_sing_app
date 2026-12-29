import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/fetch_subscription.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'dart:convert';
import 'dart:io';

part 'add_subscription_state.dart';

/// 新加的订阅默认多久自动更新一次（分钟）：本地文件不自动更新，其余每天一次。
///
/// 添加订阅时页面上不显示「更新周期」那一栏，所以保存时按链接算，不能读那个看不见的
/// 输入框：选过文件再换成网址时，输入框里留着的是空的，订阅会被悄悄存成「不自动更新」。
int? defaultUpdateIntervalFor(String link) {
  try {
    return ProfileService.parseSubscribeLink(link.trim()).isScheme('file') ? null : 1440;
  } catch (_) {
    // 认不出来的按网址算；保存时的校验会另外报错
    return 1440;
  }
}

/// 从剪贴板里的文字取出订阅链接。没有内容时是空串。
///
/// 复制来的常常是「链接 + 换行 + 说明文字」：只看第一行。第一行是网址时取到第一个空白为止
/// （网址里没有空白）；是本地路径（Windows 盘符、UNC、`file://`）时整行都要——路径里可以有
/// 空格，在空格处截断会读到别的文件。
String pastedLink(String? clipboard) {
  final line = (clipboard ?? '').trim().split(RegExp(r'[\r\n]+')).first.trim();
  if (line.isEmpty) return '';
  final localPath = RegExp(r'^([A-Za-z]:[\\/]|\\\\|file://)', caseSensitive: false).hasMatch(line);
  return localPath ? line : line.split(RegExp(r'\s+')).first;
}

/// 文件名的扩展名是不是本地订阅支持的（json、yaml、yml、txt）。
///
/// Android 上选文件时不能把扩展名交给系统去过滤：系统把 .yaml 登记成
/// `application/octet-stream`，按扩展名换出来的类型对不上，文件在选择器里是灰的、点不了
/// （在 Android 17 真机上见到）。所以 Android 上不过滤，选完用这个函数判断。
bool isLocalSubscriptionFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return false;
  return FlutterSingBoxConstants.localSubscriptionFileExtensions.contains(name.substring(dot + 1).toLowerCase());
}

/// 输入框里的内容像不像订阅链接：以 http://、https://、file:// 开头（不分大小写，不管两头的空白），
/// 或者是 Windows 的盘符路径、UNC 路径（保存时 [ProfileService.parseSubscribeLink] 把它们
/// 当本地文件；判断用的是同一个函数，不另写一套）。
///
/// 只用来在输入框下面提醒一句「这不像订阅链接」；拦不拦保存看 [AddSubscriptionCubit.validateLink]。空的不提醒；正在敲开头那几个
/// 字母（「htt」）时也不提醒——还没敲完。
bool looksLikeSubscriptionLink(String text) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return true;
  const schemes = ['http://', 'https://', 'file://'];
  if (schemes.any((s) => t.startsWith(s) || s.startsWith(t))) return true;
  // 正在敲盘符（「C」「C:」）或 UNC 的开头（一个反斜杠）：还没敲完
  if (RegExp(r'^[a-z]:?$').hasMatch(t) || t == r'\') return true;
  try {
    return ProfileService.parseSubscribeLink(text.trim()).isScheme('file');
  } catch (_) {
    return false;
  }
}

/// 开头对不对，能不能去读：http://、https://、file:，或者 Windows 的盘符路径、UNC 路径
/// （保存时 [ProfileService.parseSubscribeLink] 把它们当本地文件）。点「保存」时看，没敲完的不算对。
bool hasSubscriptionScheme(String text) =>
    RegExp(r'^(https?://|file:|[a-z]:[\\/]|\\\\)', caseSensitive: false).hasMatch(text.trim());

/// 单个节点的分享链接用的协议头（不分大小写）。这类链接不是订阅：保存时不去下载，直接说明。
const _nodeLinkSchemes = {'ss', 'ssr', 'vmess', 'vless', 'trojan', 'hysteria', 'hysteria2', 'hy2', 'tuic', 'anytls'};

/// 填的是不是单个节点的分享链接（ss://、vmess:// 等）。
bool isNodeShareLink(String text) {
  final match = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*)://').firstMatch(text.trim());
  return match != null && _nodeLinkSchemes.contains(match.group(1)!.toLowerCase());
}

/// 下载并解析一份订阅（可注入：测试用它决定保存的结果）。
typedef SubscriptionFetch =
    Future<SubscriptionFetchResult> Function({required Uri link, String? name, String? userAgent});

/// 添加/编辑订阅中枢：表单数据态 + 校验 + 保存。
/// `GlobalKey<FormState>` 由页面持有，页面完成 validate/save 后再调用保存方法。
class AddSubscriptionCubit extends Cubit<AddSubscriptionState> {
  AddSubscriptionCubit({SubscriptionFetch? fetch})
    : _fetch = fetch ?? fetchSubscription,
      super(const AddSubscriptionState());

  /// 实际的下载入口；默认就是 [fetchSubscription]。
  final SubscriptionFetch _fetch;

  void updateName(String? value) {
    emit(state.copyWith(name: value));
  }

  void updateLink(String value) {
    emit(state.copyWith(link: value.trim()));
  }

  void updateInterval(int? value) {
    emit(state.copyWith(interval: value));
  }

  /// 编辑模式：以现有行初始化个性化三字段（页面 initState 回填时调用）。
  /// UA / 测速 URL 文本框经 onSaved 覆盖状态，这里主要落 allowInsecure
  /// 初值——三态开关不是 FormField，不经 onSaved 链路。
  void initPersonalization(ProfileEntry profile) {
    emit(
      AddSubscriptionState(
        name: state.name,
        link: state.link,
        interval: state.interval,
        userAgent: profile.userAgent,
        testUrl: profile.testUrl,
        allowInsecure: profile.allowInsecure,
        error: state.error,
        isLoading: state.isLoading,
      ),
    );
  }

  /// 更新按订阅 UA：空白输入归一为 null（= 清除定制，回退全局）。
  /// 须能显式置 null，copyWith 的 `?? this.x` 语义做不到，故整态重建。
  void updateUserAgent(String? value) {
    final trimmed = value?.trim();
    emit(
      AddSubscriptionState(
        name: state.name,
        link: state.link,
        interval: state.interval,
        userAgent: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        testUrl: state.testUrl,
        allowInsecure: state.allowInsecure,
        error: state.error,
        isLoading: state.isLoading,
      ),
    );
  }

  /// 更新按订阅测速 URL：空白输入归一为 null（= 清除定制，回退全局）。
  void updateTestUrl(String? value) {
    final trimmed = value?.trim();
    emit(
      AddSubscriptionState(
        name: state.name,
        link: state.link,
        interval: state.interval,
        userAgent: state.userAgent,
        testUrl: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        allowInsecure: state.allowInsecure,
        error: state.error,
        isLoading: state.isLoading,
      ),
    );
  }

  /// 更新跳过证书校验三态：null = 跟随全局 / true 开 / false 关。
  void updateAllowInsecure(bool? value) {
    emit(
      AddSubscriptionState(
        name: state.name,
        link: state.link,
        interval: state.interval,
        userAgent: state.userAgent,
        testUrl: state.testUrl,
        allowInsecure: value,
        error: state.error,
        isLoading: state.isLoading,
      ),
    );
  }

  /// [schemeMsg]：开头不是 http://、https:// 时的说明（少写了、冒号是全角的）。这样的去下载一定失败，
  /// 报出来的原因还会像网络问题。单个节点的链接放过去，保存时另有一句说明它是什么。
  String? validateLink(String? value, String emptyMsg, String errorMsg, String schemeMsg) {
    // 保存时会去掉首尾空白，这里校验的是同一段文字
    final link = value?.trim() ?? '';
    if (link.isEmpty) {
      return emptyMsg;
    }
    if (!hasSubscriptionScheme(link) && !isNodeShareLink(link)) return schemeMsg;
    try {
      ProfileService.parseSubscribeLink(link);
    } catch (_) {
      return errorMsg;
    }
    return null;
  }

  String? validateInterval(String? value, String errorMsg) {
    if (value?.isNotEmpty == true) {
      final intValue = int.tryParse(value!);
      if (intValue == null || intValue < 15) {
        return errorMsg;
      }
      return null;
    }
    return null;
  }

  /// 正在进行的那一次添加保存；取消或结束时清掉。下载迟到回来时拿它对一下：不是自己了就是被取消了。
  Object? _pendingSave;

  /// 取消正在进行的添加保存：马上停止转圈。插件的下载不能中途停下，它在后台跑完；
  /// 回来的结果丢掉，不写库、不选中。
  ///
  /// 返回有没有取消成。下载已经回来、开始写库以后不能再取消，返回 false，保存照常完成。
  bool cancelSave() {
    if (_pendingSave == null) return false;
    _pendingSave = null;
    if (!isClosed) emit(state.copyWith(isLoading: false));
    return true;
  }

  /// 新增订阅：重抓解析 → 组装行落库 + 配置文件落盘。
  /// 新订阅的个性化只有一项可能有值：「允许不安全连接」（添加时遇到证书问题，就地选的）；
  /// userAgent/testUrl 等列留空回退全局。
  Future<SaveResult> saveSubscription() async {
    // 点保存那一刻的表单：下载和落库都用它。下载期间表单还可能被改（遮罩挡不住已经有焦点的
    // 键盘输入），不能让下载用一份、落库用另一份
    final form = state;
    // 单个节点链接：下载也是失败，报出来的原因还会像网络问题。不去下载，直接说明
    if (isNodeShareLink(form.link ?? '')) {
      return SaveResult(isSuccess: false, failure: SyncFailure.nodeLink);
    }
    final token = _pendingSave = Object();
    // 下载回来、没被取消：从这里起不能再取消（cancelSave 不起作用），之后写库出错照常算失败
    var committed = false;
    bool cancelled() => !committed && !identical(_pendingSave, token);
    void commit() {
      committed = true;
      _pendingSave = null;
    }
    emit(state.copyWith(isLoading: true));
    try {
      // 新订阅尚无 profile 行：下载策略取全局默认值（语义等同 resolve 链对「未定制」的回退），
      // 只有「允许不安全连接」按这一页上的选择来；下载结束后恢复全局（与 sync 的单请求收敛一致）。
      // 其余个性化要等订阅建立后在编辑页设。
      final result = await withDownloadPolicy(
        // 添加时证书校验没过，可以就地给这个订阅选「允许不安全连接」再保存：这一次下载按它来
        allowInsecure: form.allowInsecure,
        // 排队等前一个下载期间被取消的：轮到它时不再发请求（null 只在这时出现）
        download: () async => cancelled()
            ? null
            : await _fetch(
                // Windows 盘符 / UNC 路径在此归一化为 file URI，其余按普通 URL 解析
                link: ProfileService.parseSubscribeLink(form.link!),
                name: form.name,
                // 新订阅无按订阅 UA 定制，取全局默认（resolveUserAgent 的回退口径）
                userAgent: SettingsStorage().userAgent,
              ),
      );
      if (result == null || cancelled()) return SaveResult(isSuccess: false, cancelled: true);
      commit();
      final newId = await sl<ProfileRepository>().addProfile(
        // id/userOrder 为占位：分别由 DB 自增与仓库计算
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: result.name,
          url: result.subscribeUrl,
          // 订阅主页承接 fetch 结果。本地文件订阅无
          // profile-web-page-url 响应头,fetch 回退 link.host 为空串,
          // 归一为 null(该列语义:null = 无主页)
          webPageUrl: result.webPageUrl.isEmpty ? null : result.webPageUrl,
          lastUpdated:
              DateTime.fromMillisecondsSinceEpoch(result.lastUpdated),
          outboundsCount: result.outboundsCount,
          uploadBytes: result.userInfo?.upload,
          downloadBytes: result.userInfo?.download,
          totalBytes: result.userInfo?.total,
          expireAt: result.userInfo?.expire,
          // fetchAndParse 无此参，表单值在组装行时写入
          autoUpdateInterval: form.interval,
          // 添加时选的证书策略存进这个订阅（没选过是 null = 跟随全局）
          allowInsecure: form.allowInsecure,
        ),
        configJson: jsonEncode(result.singBox.toJson()),
      );
      // 跳过的节点记到新订阅的条目上：这一页保存后就关了，只能在条目上告诉用户
      sl<SubscriptionItemCubit>().noteSkipped(newId, MergeSingboxConfig.skippedNodes(result));
      sl<SubsCubit>().reload();
      final profileCubit = sl<ProfileCubit>();
      if (!await _canConnectWith(profileCubit.state.profileId)) {
        await profileCubit.select(newId);
      }
      // 页面可能已经关了（Cubit 跟着页面走）：结果照样返回，只是不再发状态
      if (!isClosed) emit(state.copyWith(isLoading: false));
      return SaveResult(isSuccess: true);
    } on DioException catch (e) {
      if (cancelled()) return SaveResult(isSuccess: false, cancelled: true);
      commit();
      // 统一翻译为用户可读提示（证书校验失败、网络不可达等）
      final errorMsg = translateSubscriptionError(e);
      // 原文（多半是英文）进日志；页面上按类别写中文的原因
      AppLogger.w('保存订阅失败', tag: 'AddSubscriptionCubit', error: e);
      // 页面可能已经关了（Cubit 跟着页面走）：结果照样返回，只是不再发状态
      if (!isClosed) emit(state.copyWith(isLoading: false));
      return SaveResult(
        isSuccess: false,
        errorMsg: errorMsg,
        failure: classifySyncFailure(e),
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      if (cancelled()) return SaveResult(isSuccess: false, cancelled: true);
      commit();
      AppLogger.w('保存订阅失败', tag: 'AddSubscriptionCubit', error: e);
      // 页面可能已经关了（Cubit 跟着页面走）：结果照样返回，只是不再发状态
      if (!isClosed) emit(state.copyWith(isLoading: false));
      return SaveResult(
        isSuccess: false,
        errorMsg: e.toString(),
        failure: classifySyncFailure(e),
        nodes: rejectedNodesOf(e),
      );
    }
  }

  /// 当前订阅 [id] 能不能拿来连接：有这一行，配置文件也在。
  ///
  /// Windows 上数据库在 Roaming 目录，订阅的配置文件在 Local 目录。卸载程序以前只删 Local，
  /// Roaming 里的数据库会留下：重装后当前订阅的行还在、配置文件没了（手机、主页和电视上这一行读不出配置、
  /// 不显示；桌面的订阅表照样列出，写「配置文件读不到」）。这时新加的订阅要成为当前，否则生效配置写不出来，
  /// 连接时内核读不到。
  static Future<bool> _canConnectWith(int id) async {
    if (id <= 0 || sl<ProfileRepository>().getProfile(id) == null) return false;
    return File(await CoreStorage().getProfilePath(id)).exists();
  }

  /// 编辑保存：更新 name/url/autoUpdateInterval 与个性化三字段
  /// （个性化传 null 即写 NULL 清除定制，回退全局）。
  ///
  /// 页面持有的 [profile] 是 initState 时的快照：后台自动更新可能已在此期间
  /// 写入 lastUpdated/用量等字段。这里先重读仓库最新行作为基底，仅覆盖表单
  /// 编辑字段，避免用旧快照整行回写把后台更新静默回滚。
  ///
  /// 行更新经仓库异步落库，完成后才返回（页面据此关页/提示）。
  ///
  /// 保存后在三种情况下重新抓一次：是当前订阅（原有行为）；链接改了；条目上记着上一次
  /// 更新失败、并且这次改了影响抓取的设置（链接、UA、跳过证书校验）。后两种对任何订阅都做：
  /// 从失败行点「编辑」改好以后，失败行要能撤掉，条目缓存里的链接也要是新的。别的情况
  /// （只改了名字、周期，包括失败过的订阅）不发请求，就地把缓存里的行换成新的。
  ///
  /// [toast] 为假时那一次更新失败不弹提示条：从订阅页进的编辑用它（回到订阅页，条目里
  /// 有那一行）。由调用方说明自己从哪里来，这里不去猜。
  Future<SaveResult> updateProfile(ProfileEntry profile, {bool toast = true}) async {
    // 点保存那一刻的表单：写库是异步的，这期间表单还能改；写库和「要不要重抓」的判断用同一份
    final form = state;
    final repository = sl<ProfileRepository>();
    final latest = repository.getProfile(profile.id) ?? profile;
    await repository.updateProfile(
      latest.copyWith(
        name: form.name,
        url: form.link,
        autoUpdateInterval: Value(form.interval),
        userAgent: Value(form.userAgent),
        testUrl: Value(form.testUrl),
        allowInsecure: Value(form.allowInsecure),
      ),
    );
    sl<SubsCubit>().reload();
    final items = sl<SubscriptionItemCubit>();
    final isCurrent = sl<ProfileCubit>().state.profileId == profile.id;
    final linkChanged = latest.url != form.link;
    final hadFailed = items.state.entryOf(profile.id)?.failure != null;
    // 影响「抓不抓得到」的设置改了没有：上一次失败过、这次改了其中一项（例如打开了这个订阅的
    // 「允许不安全连接」），保存就是在重试。只改了名字、周期不算
    final fetchSettingsChanged =
        linkChanged || latest.userAgent != form.userAgent || latest.allowInsecure != form.allowInsecure;
    if (isCurrent || linkChanged || (hadFailed && fetchSettingsChanged)) {
      // rerunIfInFlight：在途同步抓的是旧 URL，其结果会被丢弃；必须等它
      // 结束后以刚落库的新值再抓一次，编辑后的 URL 才会真正生效。
      items.sync(profile.id, rerunIfInFlight: true, toast: toast);
    } else {
      // 不触发 sync 时：就地把缓存里的行换成刚落库的新行（保留已解析
      // 配置与同步状态），否则订阅卡一直显示旧名称
      final updated = repository.getProfile(profile.id);
      if (updated != null) {
        items.updateCachedProfile(profile.id, updated);
      }
    }
    return SaveResult(isSuccess: true);
  }
}

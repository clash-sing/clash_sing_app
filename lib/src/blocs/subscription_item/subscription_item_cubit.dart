import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/fetch_subscription.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/selected_outbounds.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

part 'subscription_item_state.dart';

/// 订阅抓取函数：下载并解析一份订阅（可注入，单测据此确定性控制竞态窗口）。
typedef ProfileFetcher =
    Future<SubscriptionFetchResult> Function(ProfileEntry profile);

/// 订阅条目中枢：按 profileId 缓存 ProfileEntry + SingBox，替代原 family provider
/// `subscriptionItemVMProvider(profileId)`。跨页共享同一缓存。
class SubscriptionItemCubit extends Cubit<SubscriptionItemsState> {
  SubscriptionItemCubit({ProfileFetcher? fetcher})
    : fetcher = fetcher ?? _defaultFetcher,
      super(const SubscriptionItemsState());

  /// 实际抓取入口；默认实现与直接调用 [fetchSubscription] 等价。
  /// 后台更新在外面包一层，让下载可以中途停下。
  ProfileFetcher fetcher;

  /// 默认抓取：下载策略按订阅 resolve 且单请求收敛——证书校验开关仅在该次
  /// 抓取期间为该订阅的有效值，结束后（无论成败）恢复全局默认。
  static Future<SubscriptionFetchResult> _defaultFetcher(
    ProfileEntry profile,
  ) {
    return withDownloadPolicy(
      profile: profile,
      download: () async => fetchSubscription(
        link: Uri.parse(profile.url),
        name: profile.name,
        userAgent: resolveUserAgent(profile),
        selected: await selectedOutboundsFor(profile.id),
      ),
    );
  }

  /// 最近一次更新有没有把新内容合并进生效配置：不是选中的订阅、内容没变、更新或合并失败都为假。
  /// 不抛出。[sync] 不等合并，后台更新订阅在结束进程之前要等它。
  Future<bool> applied = Future<bool>.value(false);

  /// 选中订阅的新内容马上要写进数据库时调用。后台更新用它记下「内核还没有用上」。
  void Function()? beforeSelectedChange;

  /// 正在读的条目：每个订阅正在进行的那一次读取。
  final Map<int, Future<void>> _loading = {};

  /// 添加订阅时跳过的节点，条目还没加载时先放在这里，加载完记到条目上。
  final Map<int, List<SkippedOutbound>> _pendingSkipped = {};

  /// 记下添加订阅时跳过的节点（更新时跳过的由 [sync] 自己记）。
  ///
  /// 添加页保存后就关了，跳过的节点只能留在订阅条目上告诉用户。新订阅的条目这时多半还没
  /// 加载：先记着，等 [ensureLoaded] 加载完再记到条目上。
  void noteSkipped(int profileId, List<SkippedOutbound> skipped) {
    final entry = state.entryOf(profileId);
    if (entry != null && !entry.isLoading) {
      _put(profileId, entry.copyWith(skipped: skipped));
      return;
    }
    if (skipped.isEmpty) {
      _pendingSkipped.remove(profileId);
    } else {
      _pendingSkipped[profileId] = skipped;
    }
  }

  /// 首次需要时加载，返回时条目已经读好（或读失败）：已经读过的直接返回，不重读；正在读的等那一次读完，
  /// 不读第二遍。
  Future<void> ensureLoaded(int profileId) async {
    // 先看是不是正在读：这时条目已经在，但还是加载中的
    final loading = _loading[profileId];
    if (loading != null) return loading;
    if (state.entryOf(profileId) != null) return;
    // 登记和移除放在一处：读取可能在第一个 await 以前就结束，在 _load 里移除会早于登记
    await (_loading[profileId] = _load(profileId).whenComplete(() {
      // 不返回 remove 的结果：它就是这个 future，返回了会自己等自己
      _loading.remove(profileId);
    }));
  }

  Future<void> _load(int profileId) async {
    _put(
      profileId,
      SubscriptionItemEntry(
        syncStatus: SyncStatus.loading,
        isLoading: true,
      ),
    );
    try {
      final entry = sl<ProfileRepository>().getProfile(profileId);
      if (entry == null) {
        throw Exception('Profile $profileId 不存在');
      }
      final singBox = await _getSingBox(entry);
      if (singBox == null) {
        throw Exception('Profile $profileId 无法读取订阅文件');
      }
      _put(
        profileId,
        SubscriptionItemEntry(
          profile: entry,
          singBox: singBox,
          syncStatus: SyncStatus.success,
          skipped: _pendingSkipped[profileId] ?? const [],
        ),
      );
    } catch (e) {
      _put(
        profileId,
        SubscriptionItemEntry(
          syncStatus: SyncStatus.error,
          error: e.toString(),
        ),
      );
    } finally {
      _pendingSkipped.remove(profileId);
    }
  }

  /// 数据库里的订阅行和条目上的不一样时，重新读这个条目：安卓的后台更新是另一个进程做的，
  /// 这里收不到通知。先由调用方刷新 [ProfileRepository]。正在加载、正在更新的条目不动。
  /// 后台那一次跳过了哪些节点这里不知道，重读出来的条目上不留上一次的。
  Future<void> reloadChanged() async {
    bool busy(int id) => _loading.containsKey(id) || _syncing.containsKey(id);
    for (final id in state.items.keys.toList()) {
      final latest = sl<ProfileRepository>().getProfile(id);
      if (latest == null || busy(id) || latest == state.entryOf(id)?.profile) continue;
      // 文件读不了的条目留着原样，不影响别的
      try {
        final singBox = await _getSingBox(latest);
        if (singBox == null || busy(id)) continue;
        _put(
          id,
          SubscriptionItemEntry(
            profile: latest,
            singBox: singBox,
            syncStatus: SyncStatus.success,
          ),
        );
      } catch (e) {
        AppLogger.w('重新读订阅失败: profile=$id', tag: 'SubscriptionItemCubit', error: e);
      }
    }
  }

  /// 配置文件现在的内容；文件不在或读不了时为 null。
  Future<String?> _readConfigFile(int profileId) async {
    try {
      final file = File(await CoreStorage().getProfilePath(profileId));
      return await file.exists() ? await file.readAsString() : null;
    } catch (_) {
      return null;
    }
  }

  /// 读订阅的配置文件（路径由 CoreStorage 派生，与仓库落盘路径同规则）。
  Future<SingBox?> _getSingBox(ProfileEntry entry) async {
    final file = File(await CoreStorage().getProfilePath(entry.id));
    if (!await file.exists()) {
      return null;
    } else {
      final content = await file.readAsString();
      Map<String, dynamic> map = jsonDecode(content);
      return SingBox.fromJson(map);
    }
  }

  /// 同一 profile 的在途同步 future：并发调用复用，避免重复抓取与重复落库。
  final Map<int, Future<bool>> _syncing = {};

  /// 排在在途同步后面的重抓（[sync] 的 rerunIfInFlight）：在途那一次结束后才开始。
  ///
  /// 重抓开始时读库里的最新行；链接改过时，在途那一次成功的结果会被丢弃。排着的时候加入的调用拿到的是重抓的结果。
  final Map<int, Future<bool>> _rerun = {};

  /// 排着的重抓失败时弹不弹提示条：加入它的调用里有一方不要提示条（[sync] 的 toast 为假），就不弹。
  final Map<int, bool> _rerunToast = {};

  /// 在途的更新有不要提示条的一方加入过（[sync] 的 toast 为假）：这一次失败不弹提示条。
  final Set<int> _quietRun = {};

  /// 结果已经有人登记过、由登记的那一方告诉用户的更新（[_syncing] 或 [_rerun] 里的 future）。
  /// 那一次更新结束时清掉；排着的重抓开始时，登记跟着转到它开始的那一次。
  final Set<Future<bool>> _resultClaimed = {};

  /// 为 [run]（调用方刚从 [sync] 拿到的 future）登记「结束时由登记的一方告诉结果」。[run] 必须是
  /// 这个订阅现在加入会拿到的那一次（排着的重抓，没有时是在途的那一次）：不是时（例如两步之间排上了
  /// 重抓）返回假、不登记。还没登记过时记下并返回真；已经登记过返回假。
  ///
  /// 登记的有：页面发起的更新、「更新全部」（它在全部结束后说一句汇总）。自动更新、编辑保存后的
  /// 重抓不登记、也不播报，页面加入它们时由页面登记一次。一次更新只告诉一次结果。
  bool claimResult(int profileId, Future<bool> run) {
    final target = _rerun[profileId] ?? _syncing[profileId];
    return identical(target, run) && _resultClaimed.add(run);
  }

  /// 重新导入订阅：重抓解析后整行更新（含用量/节点数/时间戳）并重写配置
  /// 文件；成功后刷新缓存。当前选中的订阅在配置内容变了时（以及以 [rerunIfInFlight]
  /// 发起的编辑保存重抓时）才重新合并配置，连接中重载内核；内容没变时不合并、不重载。
  ///
  /// 成功返回 true；profile 不存在 / 加载失败 / 抓取或落库失败返回 false。
  /// [silent] 为真时失败不弹 SnackBar（自动更新等无界面场景）。两种情况失败都记日志，
  /// 也都把失败的类别记在条目上（界面在条目里留一行，留到下一次成功）。
  ///
  /// [rerunIfInFlight] 为真且在途同步存在时，本调用先等在途同步结束，
  /// 再发起一次全新同步（返回新的 future）。编辑保存路径必须用它：在途
  /// 抓取用的是旧 URL，其结果会在 `_sync` 内因 URL 变更被丢弃，不重跑
  /// 就永远抓不到新 URL。为假时并发调用复用同一在途 future。
  /// 为真时成功后选中订阅总会重新合并配置，不看内容变没变：编辑保存可能只改了
  /// 合并要读的名称、测速地址。
  ///
  /// 已经排着重抓时，不管 [rerunIfInFlight] 真假，调用拿到的都是那一次重抓：它开始时读的是库里
  /// 的最新行（链接改过时，在途那一次成功的结果会被丢弃）。加入的调用 [toast] 为假时，那一次重抓失败也不弹提示条。
  ///
  /// [toast] 为假时失败不弹提示条，但不是静默：在订阅页上发起的更新用它——那一页上
  /// 条目自己会留一行「更新失败：原因」，再弹同一句话是重复。由调用方说明自己在哪里，
  /// 这里不去猜当前是哪个页面。
  ///
  /// 复用在途的更新时（上面两种情况之外的并发调用），弹不弹提示条以先发起的那一次为准：
  /// 后来的调用拿到的是同一个 future，它自己的 [silent] 不起作用；只有 [toast] 为假会让
  /// 那一次失败不弹提示条（订阅页加入别处发起的更新时，那一页不弹提示条）。
  Future<bool> sync(
    int profileId, {
    bool silent = false,
    bool rerunIfInFlight = false,
    bool toast = true,
  }) {
    // 已经排着重抓：它开始时读库里的最新行，再要求重抓或加入都拿它
    final queued = _rerun[profileId];
    if (queued != null) {
      if (!toast) _rerunToast[profileId] = false;
      return queued;
    }
    final existing = _syncing[profileId];
    if (existing != null) {
      if (!rerunIfInFlight) {
        if (!toast) _quietRun.add(profileId);
        return existing;
      }
      late final Future<bool> rerun;
      // 在途 future 设计上不抛异常；仍兜底，避免污染调用方的结果
      rerun = existing.catchError((Object _) => false).then((_) {
        _rerun.remove(profileId);
        final next = sync(
          profileId,
          silent: silent,
          rerunIfInFlight: true,
          toast: _rerunToast.remove(profileId) ?? toast,
        );
        // 排着的时候有人登记过结果：登记跟着转到这一次
        if (_resultClaimed.remove(rerun)) _resultClaimed.add(next);
        return next;
      });
      _rerun[profileId] = rerun;
      _rerunToast[profileId] = toast;
      return rerun;
    }
    // 同步登记在途 future：两次紧邻调用必须拿到同一实例
    late final Future<bool> future;
    future = _sync(profileId, silent: silent, toast: toast, forceMerge: rerunIfInFlight)
        .whenComplete(() {
      // 必须丢弃 remove 的返回值：它即本在途 future 自身，
      // whenComplete 会把返回的 future 当作待等待对象而自锁。
      _syncing.remove(profileId);
      _quietRun.remove(profileId);
      _resultClaimed.remove(future);
    });
    _syncing[profileId] = future;
    return future;
  }

  Future<bool> _sync(
    int profileId, {
    required bool silent,
    required bool toast,
    required bool forceMerge,
  }) async {
    applied = Future<bool>.value(false);
    // 兜底：ensureLoaded/getProfile 抛错时 catch 里仍可组装错误态条目
    ProfileEntry? profile;
    SubscriptionItemEntry? entry;
    try {
      await ensureLoaded(profileId);
      final repository = sl<ProfileRepository>();
      // 抓取前快照（而非缓存条目）：编辑保存会立即触发本方法，
      // url/name 必须用已落库的新值。该快照只用于发起抓取与竞态比对，
      // 落库基底必须用抓取结束时的最新行（见下）。
      final snapshot = repository.getProfile(profileId);
      profile = snapshot;
      entry = state.entryOf(profileId);
      if (snapshot == null) return false;

      _put(
        profileId,
        (entry ?? const SubscriptionItemEntry())
            .copyWith(syncStatus: SyncStatus.loading),
      );
      final result = await fetcher(snapshot);
      // 抓取期间用户可能已编辑/删除该行：以抓取结束时的最新行为准，
      // 不能用抓取前的快照整行回写（会静默回滚期间保存的编辑）。
      final latest = repository.getProfile(profileId);
      if (latest == null) {
        // 抓取期间被删除：不落库、不写配置文件
        return false;
      }
      if (latest.url != snapshot.url) {
        // 抓取期间 URL 被改：本次结果属于旧 URL，整体丢弃（行与配置文件
        // 都不写），仅把最新行刷进缓存。编辑保存路径会以 rerunIfInFlight
        // 重抓新 URL；这里不算失败，不建失败退避。
        _put(
          profileId,
          SubscriptionItemEntry(
            profile: latest,
            singBox: entry?.singBox,
            syncStatus: SyncStatus.success,
            skipped: entry?.skipped ?? const [],
          ),
        );
        AppLogger.w(
          '订阅 URL 在抓取期间变更，丢弃过期抓取结果: '
          'profile=$profileId name=${latest.name}',
          tag: 'SubscriptionItemCubit',
        );
        return true;
      }
      final configJson = jsonEncode(result.singBox.toJson());
      // 内容和配置文件里的一样：配置不用重新合并，连接中也不重载内核（重载会断开正在进行的连接）。
      // [forceMerge]（编辑保存的重抓）不看内容，照旧合并。这时还不是选中的订阅不读文件比较，
      // 按变了算：写文件期间用户选中它的话，写完照旧合并，用上新内容。
      final configChanged = forceMerge ||
          sl<ProfileCubit>().state.profileId != profileId ||
          configJson != await _readConfigFile(profileId);
      if (configChanged && sl<ProfileCubit>().state.profileId == profileId) beforeSelectedChange?.call();
      await repository.updateProfile(
        // 以最新行为基底：仅覆盖抓取派生字段，期间保存的 name/周期/UA 等保留
        latest.copyWith(
          outboundsCount: Value(result.outboundsCount),
          // 响应头缺用量项时保留旧值（不回抹）
          uploadBytes: Value(result.userInfo?.upload ?? latest.uploadBytes),
          downloadBytes:
              Value(result.userInfo?.download ?? latest.downloadBytes),
          totalBytes: Value(result.userInfo?.total ?? latest.totalBytes),
          expireAt: Value(result.userInfo?.expire ?? latest.expireAt),
          // 订阅主页承接 fetch 结果：本地文件订阅回退 host 为空串，
          // 归一为 null（清掉旧行可能残留的主页链接；该列语义：null = 无主页）
          webPageUrl: Value(
            result.webPageUrl.isEmpty ? null : result.webPageUrl,
          ),
          lastUpdated:
              Value(DateTime.fromMillisecondsSinceEpoch(result.lastUpdated)),
          url: result.subscribeUrl,
        ),
        configJson: configJson,
      );
      // updateProfile 完成后缓存必已刷新，同步读即最新行
      final updatedProfile = repository.getProfile(profileId)!;
      _put(
        profileId,
        SubscriptionItemEntry(
          profile: updatedProfile,
          singBox: result.singBox,
          syncStatus: SyncStatus.success,
          skipped: MergeSingboxConfig.skippedNodes(result),
        ),
      );
      final profileCubit = sl<ProfileCubit>();
      if (configChanged && updatedProfile.id == profileCubit.state.profileId) {
        _tellIfSelectedNodeGone(profileId, before: entry?.singBox, after: result.singBox);
        // fire-and-forget：select 内的落库/配置合并失败不能冒泡到全局
        // PlatformDispatcher.onError（否则会额外弹「Unhandled ...」SnackBar），
        // 也不影响本次同步结果——仅记日志。
        applied = profileCubit.select(updatedProfile.id).then((_) => true, onError: (
          Object e,
          StackTrace s,
        ) {
          AppLogger.w(
            '刷新选中订阅配置失败(忽略): profile=${updatedProfile.id}',
            tag: 'SubscriptionItemCubit',
            error: e,
            stackTrace: s,
          );
          return false;
        });
      }
      return true;
    } catch (e) {
      // 归成类别记在条目上：界面在条目里留一行「更新失败：原因」，留到下一次成功
      final failure = classifySyncFailure(e);
      // 抓取期间用户可能已编辑保存：失败时也以库里的最新行为准，
      // 不把抓取前的旧行写回缓存（否则订阅卡回到旧名称）
      ProfileEntry? latest;
      try {
        latest = sl<ProfileRepository>().getProfile(profileId);
      } catch (_) {
        latest = null;
      }
      _put(
        profileId,
        (entry ?? const SubscriptionItemEntry())
            .copyWith(
              profile: latest,
              syncStatus: SyncStatus.error,
              failure: failure,
              failureNodes: rejectedNodesOf(e),
            ),
      );
      // 原文进日志（静默的自动更新也记）
      AppLogger.w(
        '${silent ? '自动更新' : '更新'}订阅失败: profile=$profileId name=${profile?.name ?? ''}',
        tag: 'SubscriptionItemCubit',
        error: e,
      );
      if (!silent && toast && !_quietRun.contains(profileId)) {
        // 提示条用下载错误自己的那句话（连接超时、接收超时、HTTP 状态码各不相同），
        // TV、桌面、手机都一样。条目里留的那一行才用类别
        SnackBarUtil.showError(_failureToast(e));
      }
      return false;
    }
  }

  /// 正在用的节点原来在，更新后的内容里没有了：说一句。换成哪个由写配置的那一步定，这里不改选择。
  static void _tellIfSelectedNodeGone(int profileId, {required SingBox? before, required SingBox after}) {
    final context = SnackBarUtil.messengerContext;
    final selected = SettingsStorage().everSelectedOutboundsFor(profileId);
    if (before == null || context == null || selected == null) return;
    List<String>? membersOf(SingBox config, String group) =>
        config.outbounds.whereType<SelectorOutbound>().firstWhereOrNull((s) => s.tag == group)?.outbounds;
    // 从主页显示的那个组一层一层往里看，直到选着的不是手动选择组
    final seen = <String>{};
    String? group = before.groups.isEmpty ? null : before.defaultGroup;
    while (group != null && seen.add(group)) {
      final node = selected[group];
      if (node == null || membersOf(before, group)?.contains(node) != true) return;
      if (membersOf(after, group)?.contains(node) != true) {
        SnackBarUtil.show(S.of(context).selectedNodeGone(shortName(displayNodeName(node))));
        return;
      }
      group = node;
    }
  }

  static String _failureToast(Object error) {
    if (error is DioException) return translateSubscriptionError(error);
    final failure = classifySyncFailure(error);
    final context = SnackBarUtil.messengerContext;
    if (failure != SyncFailure.other && context != null) {
      return syncFailedText(S.of(context), failure, nodes: rejectedNodesOf(error));
    }
    return error.toString();
  }

  /// 删除订阅后清理缓存（避免已删除 profile 的条目残留）。
  void invalidate(int profileId) {
    _pendingSkipped.remove(profileId);
    final items = Map<int, SubscriptionItemEntry>.from(state.items)..remove(profileId);
    emit(SubscriptionItemsState(items: items));
  }

  /// 编辑保存后就地更新缓存里的订阅行：只换 [ProfileEntry]，保留已解析的
  /// SingBox 与同步状态。
  ///
  /// 不能改用 [invalidate]——那会清掉整条缓存，订阅卡在重载完成前渲染为空，
  /// 且上次同步失败的标记会被重新加载写成 success 而无声洗掉。
  void updateCachedProfile(int profileId, ProfileEntry profile) {
    final entry = state.entryOf(profileId);
    if (entry == null) return;
    _put(profileId, entry.copyWith(profile: profile));
  }

  void _put(int profileId, SubscriptionItemEntry entry) {
    emit(
      SubscriptionItemsState(
        items: {...state.items, profileId: entry},
      ),
    );
  }
}

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'dart:convert';
import 'dart:io';

part 'subscription_item_state.dart';

/// 订阅条目中枢：按 profileId 缓存 ProfileEntry + SingBox，替代原 family provider
/// `subscriptionItemVMProvider(profileId)`。跨页共享同一缓存。
class SubscriptionItemCubit extends Cubit<SubscriptionItemsState> {
  SubscriptionItemCubit() : super(const SubscriptionItemsState());

  final Set<int> _loading = {};

  /// 首次需要时加载；已加载或加载中的 profileId 直接跳过。
  Future<void> ensureLoaded(int profileId) async {
    if (state.entryOf(profileId) != null || _loading.contains(profileId)) {
      return;
    }
    await _load(profileId);
  }

  Future<void> _load(int profileId) async {
    _loading.add(profileId);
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
      _loading.remove(profileId);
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

  /// 重新导入订阅：重抓解析后整行更新（含用量/节点数/时间戳）并重写配置
  /// 文件；成功后刷新缓存；当前选中订阅则触发配置合并与内核重载。
  ///
  /// 成功返回 true；profile 不存在 / 加载失败 / 抓取或落库失败返回 false。
  /// [silent] 为真时失败不弹 SnackBar（自动更新等无界面场景），仅记日志。
  Future<bool> sync(int profileId, {bool silent = false}) {
    final existing = _syncing[profileId];
    if (existing != null) return existing;
    // 同步登记在途 future：两次紧邻调用必须拿到同一实例
    final future = _sync(profileId, silent: silent).whenComplete(() {
      // 必须丢弃 remove 的返回值：它即本在途 future 自身，
      // whenComplete 会把返回的 future 当作待等待对象而自锁。
      _syncing.remove(profileId);
    });
    _syncing[profileId] = future;
    return future;
  }

  Future<bool> _sync(int profileId, {required bool silent}) async {
    // 兜底：ensureLoaded/getProfile 抛错时 catch 里仍可组装错误态条目
    ProfileEntry? profile;
    SubscriptionItemEntry? entry;
    try {
      await ensureLoaded(profileId);
      // 取仓库新鲜行（而非缓存条目）：编辑保存会立即触发本方法，
      // url/name 必须用已落库的新值——用缓存旧条目会以旧 url 重抓、
      // 以旧值为 copyWith 基底整行回写，把刚保存的编辑静默回滚。
      final freshProfile = sl<ProfileRepository>().getProfile(profileId);
      profile = freshProfile;
      entry = state.entryOf(profileId);
      if (freshProfile == null) return false;

      _put(
        profileId,
        (entry ?? const SubscriptionItemEntry())
            .copyWith(syncStatus: SyncStatus.loading),
      );
      final repository = sl<ProfileRepository>();
      // 下载策略按订阅 resolve 且单请求收敛：证书校验开关仅在该次抓取
      // 期间为该订阅的有效值，结束后（无论成败）恢复全局默认。
      final result = await withDownloadPolicy(
        profile: freshProfile,
        download: () => ProfileService().fetchAndParse(
          link: Uri.parse(freshProfile.url),
          name: freshProfile.name,
          userAgent: resolveUserAgent(freshProfile),
        ),
      );
      await repository.updateProfile(
        freshProfile.copyWith(
          outboundsCount: Value(result.outboundsCount),
          // 响应头缺用量项时保留旧值（不回抹）
          uploadBytes: Value(result.userInfo?.upload ?? freshProfile.uploadBytes),
          downloadBytes:
              Value(result.userInfo?.download ?? freshProfile.downloadBytes),
          totalBytes: Value(result.userInfo?.total ?? freshProfile.totalBytes),
          expireAt: Value(result.userInfo?.expire ?? freshProfile.expireAt),
          // 订阅主页承接 fetch 结果：本地文件订阅回退 host 为空串，
          // 归一为 null（清掉旧行可能残留的主页链接；该列语义：null = 无主页）
          webPageUrl: Value(
            result.webPageUrl.isEmpty ? null : result.webPageUrl,
          ),
          lastUpdated:
              Value(DateTime.fromMillisecondsSinceEpoch(result.lastUpdated)),
          url: result.subscribeUrl,
        ),
        configJson: jsonEncode(result.singBox.toJson()),
      );
      // updateProfile 完成后缓存必已刷新，同步读即最新行
      final updatedProfile = repository.getProfile(profileId)!;
      _put(
        profileId,
        SubscriptionItemEntry(
          profile: updatedProfile,
          singBox: result.singBox,
          syncStatus: SyncStatus.success,
        ),
      );
      final profileCubit = sl<ProfileCubit>();
      if (updatedProfile.id == profileCubit.state.profileId) {
        profileCubit.select(updatedProfile.id);
      }
      return true;
    } catch (e) {
      _put(
        profileId,
        (entry ?? const SubscriptionItemEntry())
            .copyWith(syncStatus: SyncStatus.error),
      );
      if (silent) {
        AppLogger.w(
          '自动更新订阅失败: profile=$profileId name=${profile?.name ?? ''}',
          tag: 'SubscriptionItemCubit',
          error: e,
        );
      } else {
        // DioException 统一翻译为用户可读提示（如证书校验失败）
        SnackBarUtil.showError(
          e is DioException ? translateSubscriptionError(e) : e.toString(),
        );
      }
      return false;
    }
  }

  /// 删除订阅后清理缓存（避免已删除 profile 的条目残留）。
  void invalidate(int profileId) {
    final items = Map<int, SubscriptionItemEntry>.from(state.items)..remove(profileId);
    emit(SubscriptionItemsState(items: items));
  }

  void _put(int profileId, SubscriptionItemEntry entry) {
    emit(
      SubscriptionItemsState(
        items: {...state.items, profileId: entry},
      ),
    );
  }
}

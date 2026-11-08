import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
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

  /// 重新导入订阅：重抓解析后整行更新（含用量/节点数/时间戳）并重写配置
  /// 文件；成功后刷新缓存；当前选中订阅则触发配置合并与内核重载。
  Future<void> sync(int profileId) async {
    await ensureLoaded(profileId);
    // 取仓库新鲜行（而非缓存条目）：编辑保存会立即触发本方法，
    // url/name 必须用已落库的新值——用缓存旧条目会以旧 url 重抓、
    // 以旧值为 copyWith 基底整行回写，把刚保存的编辑静默回滚。
    final profile = sl<ProfileRepository>().getProfile(profileId);
    final entry = state.entryOf(profileId);
    if (profile == null) return;

    _put(
      profileId,
      (entry ?? const SubscriptionItemEntry())
          .copyWith(syncStatus: SyncStatus.loading),
    );
    try {
      final repository = sl<ProfileRepository>();
      // 下载策略按订阅 resolve：每次抓取前把该订阅的证书校验开关写入
      // DioClient 单例、UA 用该订阅的有效值（profile 定制 → 回退全局）。
      final userAgent = prepareDownload(profile);
      final result = await ProfileService().fetchAndParse(
        link: Uri.parse(profile.url),
        name: profile.name,
        userAgent: userAgent,
      );
      await repository.updateProfile(
        profile.copyWith(
          outboundsCount: Value(result.outboundsCount),
          // 响应头缺用量项时保留旧值（不回抹）
          uploadBytes: Value(result.userInfo?.upload ?? profile.uploadBytes),
          downloadBytes:
              Value(result.userInfo?.download ?? profile.downloadBytes),
          totalBytes: Value(result.userInfo?.total ?? profile.totalBytes),
          expireAt: Value(result.userInfo?.expire ?? profile.expireAt),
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
    } catch (e) {
      _put(
        profileId,
        (entry ?? const SubscriptionItemEntry())
            .copyWith(syncStatus: SyncStatus.error),
      );
      // DioException 统一翻译为用户可读提示（如证书校验失败）
      SnackBarUtil.showError(
        e is DioException ? translateSubscriptionError(e) : e.toString(),
      );
    }
  }

  /// 下载前按订阅 resolve 下载策略：把该订阅的证书校验开关写入
  /// [DioClient] 单例（badCertificateCallback 每次握手重读该字段，改写
  /// 即时生效），并返回本次请求的 User-Agent（profile 定制 → 回退全局，
  /// 双方均未设置返回 null 由 HTTP 客户端用默认 UA）。
  ///
  /// [ProfileService.fetchAndParse] 是 await 串行调用、单 isolate 无并发
  /// 窗口，逐次覆写不会互相污染——A 订阅的宽松证书设置不会泄漏到
  /// B 订阅的下载。注意：debug 构建下插件侧回调因 `kDebugMode ||` 恒放行，
  /// 本方法只保证字段被正确赋值，真实拦截仅在 release 生效（测试亦据此
  /// 断言字段赋值而非拦截行为）。
  @visibleForTesting
  String? prepareDownload(ProfileEntry entry) {
    DioClient().allowBadCertificates = resolveAllowInsecure(entry);
    return resolveUserAgent(entry);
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

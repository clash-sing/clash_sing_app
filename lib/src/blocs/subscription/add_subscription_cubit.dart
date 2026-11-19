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

part 'add_subscription_state.dart';

/// 文件名的扩展名是不是本地订阅支持的（json、yaml、yml、txt）。
///
/// Android 上选文件时不能把扩展名交给系统去过滤：系统把 .yaml 登记成
/// `application/octet-stream`，按扩展名换出来的类型对不上，文件在选择器里是灰的、点不了
/// （三星 S24+、Android 17 实测）。所以 Android 上不过滤，选完用这个函数判断。
bool isLocalSubscriptionFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return false;
  return FlutterSingBoxConstants.localSubscriptionFileExtensions.contains(name.substring(dot + 1).toLowerCase());
}

/// 添加/编辑订阅中枢：表单数据态 + 校验 + 保存。
/// `GlobalKey<FormState>` 由页面持有，页面完成 validate/save 后再调用保存方法。
class AddSubscriptionCubit extends Cubit<AddSubscriptionState> {
  AddSubscriptionCubit() : super(const AddSubscriptionState());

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

  String? validateLink(String? value, String emptyMsg, String errorMsg) {
    if (value?.isNotEmpty != true) {
      return emptyMsg;
    }
    if (Uri.tryParse(value!) == null) {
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

  /// 新增订阅：重抓解析 → 组装行落库 + 配置文件落盘。
  /// 新订阅无按订阅个性化（userAgent/testUrl 等列留空回退全局）。
  Future<SaveResult> saveSubscription() async {
    emit(state.copyWith(isLoading: true));
    try {
      // 新订阅尚无 profile 行（个性化列均为空）：下载策略取全局默认值，
      // 语义等同 resolve 链对「未定制」的回退，下载结束后恢复全局
      // （与 sync 的单请求收敛一致）——订阅建立后才可个性化。
      final result = await withDownloadPolicy(
        download: () => ProfileService().fetchAndParse(
          // Windows 盘符 / UNC 路径在此归一化为 file URI，其余按普通 URL 解析
          link: ProfileService.parseSubscribeLink(state.link!),
          name: state.name,
          // 新订阅无按订阅 UA 定制，取全局默认（resolveUserAgent 的回退口径）
          userAgent: SettingsStorage().userAgent,
        ),
      );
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
          autoUpdateInterval: state.interval,
        ),
        configJson: jsonEncode(result.singBox.toJson()),
      );
      sl<SubsCubit>().reload();
      final profileCubit = sl<ProfileCubit>();
      if (profileCubit.state.profileId <= 0) {
        await profileCubit.select(newId);
      }
      emit(state.copyWith(isLoading: false));
      return SaveResult(isSuccess: true);
    } on DioException catch (e) {
      // 统一翻译为用户可读提示（证书校验失败、网络不可达等）
      final errorMsg = translateSubscriptionError(e);
      emit(state.copyWith(isLoading: false));
      return SaveResult(isSuccess: false, errorMsg: errorMsg);
    } catch (e) {
      emit(state.copyWith(isLoading: false));
      return SaveResult(isSuccess: false, errorMsg: e.toString());
    }
  }

  /// 编辑保存：更新 name/url/autoUpdateInterval 与个性化三字段
  /// （个性化传 null 即写 NULL 清除定制，回退全局）。
  ///
  /// 页面持有的 [profile] 是 initState 时的快照：后台自动更新可能已在此期间
  /// 写入 lastUpdated/用量等字段。这里先重读仓库最新行作为基底，仅覆盖表单
  /// 编辑字段，避免用旧快照整行回写把后台更新静默回滚。
  ///
  /// 行更新经仓库异步落库，完成后才返回（页面据此关页/提示）。
  Future<SaveResult> updateProfile(ProfileEntry profile) async {
    final repository = sl<ProfileRepository>();
    final latest = repository.getProfile(profile.id) ?? profile;
    await repository.updateProfile(
      latest.copyWith(
        name: state.name,
        url: state.link,
        autoUpdateInterval: Value(state.interval),
        userAgent: Value(state.userAgent),
        testUrl: Value(state.testUrl),
        allowInsecure: Value(state.allowInsecure),
      ),
    );
    sl<SubsCubit>().reload();
    if (sl<ProfileCubit>().state.profileId == profile.id) {
      // rerunIfInFlight：在途同步抓的是旧 URL，其结果会被丢弃；必须等它
      // 结束后以刚落库的新值再抓一次，编辑后的 URL 才会真正生效。
      sl<SubscriptionItemCubit>().sync(profile.id, rerunIfInFlight: true);
    } else {
      // 非当前订阅不触发 sync：就地把缓存里的行换成刚落库的新行（保留已解析
      // 配置与同步状态），否则订阅卡一直显示旧名称
      final updated = repository.getProfile(profile.id);
      if (updated != null) {
        sl<SubscriptionItemCubit>().updateCachedProfile(profile.id, updated);
      }
    }
    return SaveResult(isSuccess: true);
  }
}

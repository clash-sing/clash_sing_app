import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'add_subscription_state.dart';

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

  Future<SaveResult> saveSubscription() async {
    emit(state.copyWith(isLoading: true));
    try {
      final profile = await ProfileService().importProfile(
        // Windows 盘符 / UNC 路径在此归一化为 file URI，其余按普通 URL 解析
        subscribeLink: ProfileService.parseSubscribeLink(state.link!),
        name: state.name,
        autoUpdateInterval: state.interval,
        userAgent: SettingsStorage().userAgent,
      );
      sl<SubsCubit>().reload();
      final profileCubit = sl<ProfileCubit>();
      if (profileCubit.state.profileId <= 0) {
        profileCubit.select(profile.id);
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

  SaveResult updateProfile(Profile profile) {
    final newProfile = profile.copyWith(
      name: state.name,
      typed: profile.typed.copyWith(
        subscribeUrl: state.link,
        autoUpdateInterval: state.interval,
      ),
    );
    ProfileStorage().updateProfile(newProfile);
    sl<SubsCubit>().reload();
    if (sl<ProfileCubit>().state.profileId == profile.id) {
      sl<SubscriptionItemCubit>().sync(profile.id);
    }
    return SaveResult(isSuccess: true);
  }
}

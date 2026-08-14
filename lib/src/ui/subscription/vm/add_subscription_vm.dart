import 'dart:io';

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/utils/user_agent_util.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'add_subscription_vm.g.dart';

// 定义一个状态类，用于保存表单数据
class AddSubscriptionState {
  final String? name;
  final String? link;
  final int? interval;
  final String? error;
  final bool isLoading; // 加载状态

  AddSubscriptionState({this.name, this.link, this.interval, this.error, this.isLoading = false});

  // copyWith 用于更新不可变对象
  AddSubscriptionState copyWith({
    String? name,
    String? link,
    int? interval,
    String? error,
    bool? isLoading,
  }) {
    return AddSubscriptionState(
      name: name ?? this.name,
      link: link ?? this.link,
      interval: interval ?? this.interval,
      error: error ?? this.error,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

// @riverpod 自动生成 Provider，autoDispose 表示离开页面自动销毁状态
@riverpod
class AddSubscriptionVM extends _$AddSubscriptionVM {
  // 全局 Key 依然可以放在这里，方便逻辑层控制 Form
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  @override
  AddSubscriptionState build() {
    // 初始化状态
    return AddSubscriptionState();
  }

  // 更新 Name
  set subscriptionName(String? value) {
    state = state.copyWith(name: value);
  }

  // 更新 Link
  set subscriptionLink(String value) {
    state = state.copyWith(link: value.trim());
  }

  set updateInterval(int? value) {
    state = state.copyWith(interval: value);
  }

  // 校验 Link 逻辑
  String? validateLink(String? value, String emptyMsg, String errorMsg) {
    if (value?.isNotEmpty != true) {
      return emptyMsg;
    }
    // 简单校验，实际可使用正则
    if (Uri.tryParse(value!) == null) {
      return errorMsg;
    }
    return null;
  }

  // 校验 更新间隔
  String? validateInterval(String? value, String errorMsg) {
    if (value?.isNotEmpty == true) {
      final int? intValue = int.tryParse(value!);
      if (intValue == null || intValue < 15) {
        return errorMsg;
      }
      return null;
    }
    return null;
  }

  // 保存逻辑
  Future<SaveResult> saveSubscription() async {
    if (formKey.currentState?.validate() != true) {
      return SaveResult(isSuccess: false);
    }
    formKey.currentState?.save();
    state = state.copyWith(isLoading: true);
    try {
      final profile = await ProfileService().importProfile(
        subscribeLink: Uri.parse(state.link!),
        name: state.name,
        autoUpdateInterval: state.interval,
        userAgent: SettingsStorage().userAgent ?? await UserAgentUtil.getDefaultUserAgent(),
      );
      ref.read(subsVMProvider.notifier).refresh();
      if (!ref.read(stateWrapperVMProvider).hasProfile) {
        ref.read(stateWrapperVMProvider.notifier).onSelectSubscription(profile.id);
      }
      return SaveResult(isSuccess: true);
    } on DioException catch (e) {
      late String errorMsg;
      if (e.error.runtimeType == ArgumentError) {
        errorMsg = (e.error as ArgumentError).message.toString();
      } else if (e.error.runtimeType == HttpException) {
        errorMsg = (e.error as HttpException).message.toString();
      } else if (e.error.runtimeType == SocketException) {
        errorMsg = (e.error as SocketException).message.toString();
      } else {
        errorMsg = e.toString();
      }
      state = state.copyWith(isLoading: false);
      return SaveResult(isSuccess: false, errorMsg: errorMsg);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      return SaveResult(isSuccess: false, errorMsg: e.toString());
    }
  }

  SaveResult updateProfile(Profile profile) {
    if (formKey.currentState?.validate() != true) {
      return SaveResult(isSuccess: false);
    }
    formKey.currentState?.save();
    final newProfile = profile.copyWith(
      name: state.name,
      typed: profile.typed.copyWith(subscribeUrl: state.link, autoUpdateInterval: state.interval),
    );
    ProfileStorage().updateProfile(newProfile);
    ref.read(subsVMProvider.notifier).refresh();
    if (ref.read(stateWrapperVMProvider).profileId == profile.id) {
      ref.read(subscriptionItemVMProvider(profile.id).notifier).syncSubscription();
    }

    return SaveResult(isSuccess: true);
  }
}

class SaveResult {
  final bool isSuccess;
  final String? errorMsg;
  SaveResult({required this.isSuccess, this.errorMsg});
}

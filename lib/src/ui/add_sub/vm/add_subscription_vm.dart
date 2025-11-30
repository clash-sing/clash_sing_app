import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

// 这一行必须写，用于生成代码
part 'add_subscription_vm.g.dart';

// 定义一个状态类，用于保存表单数据
class AddSubscriptionState {
  final String? name;
  final String? link;
  final int? interval;
  final String? error;
  final bool isLoading; // 加载状态

  AddSubscriptionState({
    this.name,
    this.link,
    this.interval,
    this.error,
    this.isLoading = false,
  });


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
  Future<bool> saveSubscription() async {
    if (formKey.currentState?.validate() != true) {
      return false;
    }
    formKey.currentState?.save();
    state = state.copyWith(isLoading: true);
    try {
      final profile = await RemoteProfileService().importProfile(
        Uri.parse(state.link!),
        name: state.name,
        autoUpdate: false,
        autoUpdateInterval: 1440
      );
      Future.delayed(Duration(milliseconds: 10000));
      return true;
    } on DioException catch (e) {
      if (e.error.runtimeType == ArgumentError) {
        state = state.copyWith(error: (e.error as ArgumentError).message.toString(), isLoading: false);
      } else if (e.error.runtimeType == HttpException) {
        state = state.copyWith(error: (e.error as HttpException).message.toString(), isLoading: false);
      } else if (e.error.runtimeType == SocketException) {
        state = state.copyWith(error: (e.error as SocketException).message.toString(), isLoading: false);
      } else {
        state = state.copyWith(error: e.toString(), isLoading: false);
      }
      return false;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return false;
    }
  }
}
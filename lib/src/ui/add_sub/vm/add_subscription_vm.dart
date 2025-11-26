import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

// 这一行必须写，用于生成代码
part 'add_subscription_vm.g.dart';

// 定义一个状态类，用于保存表单数据
class AddSubscriptionState {
  final String name;
  final String link;
  final bool isLoading; // 可以加一个加载状态

  AddSubscriptionState({
    this.name = '',
    this.link = '',
    this.isLoading = false,
  });

  // copyWith 用于更新不可变对象
  AddSubscriptionState copyWith({
    String? name,
    String? link,
    bool? isLoading,
  }) {
    return AddSubscriptionState(
      name: name ?? this.name,
      link: link ?? this.link,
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
  void updateName(String? name) {
    state = state.copyWith(name: name);
  }

  // 更新 Link
  void updateLink(String link) {
    state = state.copyWith(link: link);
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

  // 保存逻辑
  Future<bool> saveSubscription() async {
    if (formKey.currentState?.validate() != true) {
      return false;
    }

    // 这一步会触发 TextFormField 的 onSaved，如果不使用 onSaved 而是在 onChanged 里更新状态，这行可以省略
    formKey.currentState?.save();

    // 设置加载状态
    state = state.copyWith(isLoading: true);

    try {
      // 模拟网络请求或数据库操作
      await Future.delayed(const Duration(seconds: 1));

      debugPrint('Saving: ${state.name}, ${state.link}');

      // TODO: 这里调用你的 Repository
      // await ref.read(subscriptionRepoProvider).add(...)

      return true; // 保存成功
    } catch (e) {
      debugPrint('Error: $e');
      return false;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }
}
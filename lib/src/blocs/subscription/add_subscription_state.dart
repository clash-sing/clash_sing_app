part of 'add_subscription_cubit.dart';

/// 添加/编辑订阅表单状态。
final class AddSubscriptionState extends Equatable {
  final String? name;
  final String? link;
  final int? interval;
  final String? error;
  final bool isLoading;

  const AddSubscriptionState({
    this.name,
    this.link,
    this.interval,
    this.error,
    this.isLoading = false,
  });

  @override
  List<Object?> get props => [name, link, interval, error, isLoading];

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

/// 保存结果：成功 / 失败（含用户可读错误）。
class SaveResult {
  final bool isSuccess;
  final String? errorMsg;
  SaveResult({required this.isSuccess, this.errorMsg});
}

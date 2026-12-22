part of 'add_subscription_cubit.dart';

/// 添加/编辑订阅表单状态。
final class AddSubscriptionState extends Equatable {
  final String? name;
  final String? link;
  final int? interval;

  /// 按订阅个性化（仅编辑模式可保存）：null = 未定制，回退全局设置。
  final String? userAgent;
  final String? testUrl;

  /// 跳过证书校验三态：null = 跟随全局 / true 开 / false 关。
  final bool? allowInsecure;

  final String? error;
  final bool isLoading;

  const AddSubscriptionState({
    this.name,
    this.link,
    this.interval,
    this.userAgent,
    this.testUrl,
    this.allowInsecure,
    this.error,
    this.isLoading = false,
  });

  @override
  List<Object?> get props =>
      [name, link, interval, userAgent, testUrl, allowInsecure, error, isLoading];

  AddSubscriptionState copyWith({
    String? name,
    String? link,
    int? interval,
    String? userAgent,
    String? testUrl,
    bool? allowInsecure,
    String? error,
    bool? isLoading,
  }) {
    return AddSubscriptionState(
      name: name ?? this.name,
      link: link ?? this.link,
      interval: interval ?? this.interval,
      userAgent: userAgent ?? this.userAgent,
      testUrl: testUrl ?? this.testUrl,
      allowInsecure: allowInsecure ?? this.allowInsecure,
      error: error ?? this.error,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// 保存结果：成功 / 失败（含用户可读错误）。
class SaveResult {
  final bool isSuccess;
  final String? errorMsg;

  /// 失败的类别（见 `classifySyncFailure`）。页面按它写中文的原因；[errorMsg] 是给人看的那句话
  /// （下载错误是 `translateSubscriptionError` 翻译过的，别的是异常的文本）。
  final SyncFailure? failure;

  /// [failure] 是「节点不能用、配置离不开它」时，是哪几个节点（见 `rejectedNodesOf`）。
  final List<String> nodes;

  /// 保存被取消了（见 `AddSubscriptionCubit.cancelSave`）：既不是成功也不是失败，页面什么都不写。
  final bool cancelled;

  /// 下载本身失败（`DioException`）而且服务器回了响应时，是那个状态码，例如 404、502，也可能是没跟随的 3xx。
  /// 没有响应的失败、服务器回了 200 但内容读不出来（插件解析失败）的失败、保存成功，都是 null。
  /// 页面只对 4xx、5xx 用它（见 `saveFailedText`）。
  final int? statusCode;
  SaveResult({
    required this.isSuccess,
    this.errorMsg,
    this.failure,
    this.nodes = const [],
    this.cancelled = false,
    this.statusCode,
  });
}

part of 'subscription_item_cubit.dart';

/// 订阅同步状态
enum SyncStatus { loading, success, error }

/// 单个订阅条目的快照（ProfileEntry 行 + 解析后的 SingBox + 同步状态）。
final class SubscriptionItemEntry extends Equatable {
  final ProfileEntry? profile;
  final SingBox? singBox;
  final SyncStatus syncStatus;
  final String? error;
  final bool isLoading;

  /// 最近一次更新失败的原因类别。下一次更新成功时清掉（成功时整条换成新的）；不落库，
  /// 进程重启后没有。界面据此在条目里留一行「更新失败：原因」。
  final SyncFailure? failure;

  const SubscriptionItemEntry({
    this.profile,
    this.singBox,
    this.syncStatus = SyncStatus.loading,
    this.error,
    this.isLoading = false,
    this.failure,
  });

  int? get totalData => profile?.totalBytes;

  int? get usedData {
    final int? upload = profile?.uploadBytes;
    final int? download = profile?.downloadBytes;
    if (upload != null || download != null) {
      return (upload ?? 0) + (download ?? 0);
    }
    return null;
  }

  double get usedRate {
    if (totalData == null || totalData == 0 || usedData == null) {
      return 0.0;
    }
    return usedData! / totalData!;
  }

  @override
  List<Object?> get props => [profile, singBox, syncStatus, error, isLoading, failure];

  SubscriptionItemEntry copyWith({
    ProfileEntry? profile,
    SingBox? singBox,
    SyncStatus? syncStatus,
    String? error,
    bool? isLoading,
    SyncFailure? failure,
  }) {
    return SubscriptionItemEntry(
      profile: profile ?? this.profile,
      singBox: singBox ?? this.singBox,
      syncStatus: syncStatus ?? this.syncStatus,
      error: error ?? this.error,
      isLoading: isLoading ?? this.isLoading,
      failure: failure ?? this.failure,
    );
  }
}

/// 订阅缓存总状态：profileId → 条目。
final class SubscriptionItemsState extends Equatable {
  final Map<int, SubscriptionItemEntry> items;

  const SubscriptionItemsState({this.items = const {}});

  SubscriptionItemEntry? entryOf(int profileId) => items[profileId];

  @override
  List<Object?> get props => [items];
}

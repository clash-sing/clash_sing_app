part of 'subscription_item_cubit.dart';

/// 订阅同步状态
enum SyncStatus { loading, success, error }

/// 单个订阅条目的快照（Profile + 解析后的 SingBox + 同步状态）。
final class SubscriptionItemEntry extends Equatable {
  final Profile? profile;
  final SingBox? singBox;
  final SyncStatus syncStatus;
  final String? error;
  final bool isLoading;

  const SubscriptionItemEntry({
    this.profile,
    this.singBox,
    this.syncStatus = SyncStatus.loading,
    this.error,
    this.isLoading = false,
  });

  int? get totalData => profile?.userInfo?.total;

  int? get usedData {
    final int? upload = profile?.userInfo?.upload;
    final int? download = profile?.userInfo?.download;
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
  List<Object?> get props => [profile, singBox, syncStatus, error, isLoading];

  SubscriptionItemEntry copyWith({
    Profile? profile,
    SingBox? singBox,
    SyncStatus? syncStatus,
    String? error,
    bool? isLoading,
  }) {
    return SubscriptionItemEntry(
      profile: profile ?? this.profile,
      singBox: singBox ?? this.singBox,
      syncStatus: syncStatus ?? this.syncStatus,
      error: error ?? this.error,
      isLoading: isLoading ?? this.isLoading,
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

part of 'subs_cubit.dart';

/// 订阅列表状态：本地 profile id 列表。
final class SubsState extends Equatable {
  final List<int> profileIds;

  const SubsState({this.profileIds = const []});

  @override
  List<Object?> get props => [profileIds];

  SubsState copyWith({List<int>? profileIds}) {
    return SubsState(profileIds: profileIds ?? this.profileIds);
  }
}

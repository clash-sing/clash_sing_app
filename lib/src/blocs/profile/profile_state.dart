part of 'profile_cubit.dart';

/// 选中订阅状态：当前生效的订阅 id，0 表示无选中。
final class ProfileState extends Equatable {
  final int profileId;

  const ProfileState({this.profileId = 0});

  @override
  List<Object?> get props => [profileId];

  ProfileState copyWith({int? profileId}) =>
      ProfileState(profileId: profileId ?? this.profileId);
}

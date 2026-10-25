part of 'group_cubit.dart';

/// 代理组分页状态：按当前选中链路递归展开的组列表 + 默认组。
final class GroupState extends Equatable {
  final List<ClientGroup> groups;
  final String? defaultGroup;

  const GroupState({this.groups = const [], this.defaultGroup});

  @override
  List<Object?> get props => [groups, defaultGroup];
}

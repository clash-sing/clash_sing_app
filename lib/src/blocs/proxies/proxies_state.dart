part of 'proxies_cubit.dart';

/// 代理页状态：订阅配置 + 组列表 + 节点集合。
final class ProxiesState extends Equatable {
  final SingBox? singBox;
  final List<ClientGroup> groups;
  final Set<ClientGroupItem> groupItems;

  const ProxiesState({
    this.singBox,
    this.groups = const [],
    this.groupItems = const {},
  });

  static const empty = ProxiesState();

  @override
  List<Object?> get props => [singBox, groups, groupItems];

  ProxiesState copyWith({
    SingBox? singBox,
    List<ClientGroup>? groups,
    Set<ClientGroupItem>? groupItems,
  }) {
    return ProxiesState(
      singBox: singBox ?? this.singBox,
      groups: groups ?? this.groups,
      groupItems: groupItems ?? this.groupItems,
    );
  }
}

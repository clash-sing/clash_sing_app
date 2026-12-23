part of 'home_proxies_cubit.dart';

/// 首页代理组派生状态。
final class HomeProxiesState extends Equatable {
  final String? defaultGroup;
  final ClientGroupItem? selectedGroupItem;
  final List<Outbound> outboundGroups;
  /// 配置里默认组和直连以外的全部出站，只用来估计测速要多久；能选哪些看 [groupMembers]。
  final List<Outbound> allOutbounds;

  /// 默认组里能选的成员（直连不列），按默认组里的顺序。
  final List<Outbound> groupMembers;

  const HomeProxiesState({
    this.defaultGroup,
    this.selectedGroupItem,
    required this.outboundGroups,
    required this.allOutbounds,
    this.groupMembers = const [],
  });

  static const empty = HomeProxiesState(
    outboundGroups: [],
    allOutbounds: [],
  );

  @override
  List<Object?> get props => [
    defaultGroup,
    selectedGroupItem,
    outboundGroups,
    allOutbounds,
    groupMembers,
  ];

  HomeProxiesState copyWith({
    String? defaultGroup,
    ClientGroupItem? selectedGroupItem,
    List<Outbound>? outboundGroups,
    List<Outbound>? allOutbounds,
    List<Outbound>? groupMembers,
  }) {
    return HomeProxiesState(
      defaultGroup: defaultGroup ?? this.defaultGroup,
      selectedGroupItem: selectedGroupItem ?? this.selectedGroupItem,
      outboundGroups: outboundGroups ?? this.outboundGroups,
      allOutbounds: allOutbounds ?? this.allOutbounds,
      groupMembers: groupMembers ?? this.groupMembers,
    );
  }
}

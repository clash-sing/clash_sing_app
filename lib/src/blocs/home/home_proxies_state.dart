part of 'home_proxies_cubit.dart';

/// 首页代理组派生状态。
final class HomeProxiesState extends Equatable {
  final String? defaultGroup;
  final ClientGroupItem? selectedGroupItem;
  final List<Outbound> outboundGroups;
  final List<Outbound> allOutbounds;

  const HomeProxiesState({
    this.defaultGroup,
    this.selectedGroupItem,
    required this.outboundGroups,
    required this.allOutbounds,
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
  ];

  HomeProxiesState copyWith({
    String? defaultGroup,
    ClientGroupItem? selectedGroupItem,
    List<Outbound>? outboundGroups,
    List<Outbound>? allOutbounds,
  }) {
    return HomeProxiesState(
      defaultGroup: defaultGroup ?? this.defaultGroup,
      selectedGroupItem: selectedGroupItem ?? this.selectedGroupItem,
      outboundGroups: outboundGroups ?? this.outboundGroups,
      allOutbounds: allOutbounds ?? this.allOutbounds,
    );
  }
}

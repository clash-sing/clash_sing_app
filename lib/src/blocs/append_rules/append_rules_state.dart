part of 'append_rules_cubit.dart';

/// 追加规则列表状态：本域规则行与对照展示的配置自带规则。
final class AppendRulesState extends Equatable {
  /// 本数据域（全局或某订阅）的附加规则行，position 升序。
  final List<AppendRuleEntry> entries;

  /// 对照展示的配置自带规则（订阅导入后的配置里带 outbound 的 route.rules）。
  /// 是订阅写的还是 App 默认的，看 [appDefault]。
  /// 仅订阅规则页有值；全局规则页恒为空列表。
  final List<Rule> originalRules;

  /// [originalRules] 是不是 App 默认规则：订阅的规则没有用上，或者订阅没有规则。
  final bool appDefault;

  /// 本订阅里规则可以选的代理组。全局规则页、配置还没读到、配置里没有带成员的代理组时是 null。
  final RuleGroups? groups;

  const AppendRulesState({
    required this.entries,
    required this.originalRules,
    this.appDefault = false,
    this.groups,
  });

  @override
  List<Object?> get props => [entries, originalRules, appDefault, groups];

  AppendRulesState copyWith({
    List<AppendRuleEntry>? entries,
    List<Rule>? originalRules,
    bool? appDefault,
    ValueGetter<RuleGroups?>? groups,
  }) {
    return AppendRulesState(
      entries: entries ?? this.entries,
      originalRules: originalRules ?? this.originalRules,
      appDefault: appDefault ?? this.appDefault,
      groups: groups != null ? groups() : this.groups,
    );
  }
}

part of 'append_rules_cubit.dart';

/// 追加规则列表状态：本域规则行与对照展示的订阅原始规则。
final class AppendRulesState extends Equatable {
  /// 本数据域（全局或某订阅）的附加规则行，position 升序。
  final List<AppendRuleEntry> entries;

  /// 对照展示的订阅原始规则（带 outbound 的 route.rules）。
  /// 仅订阅规则页有值；全局规则页恒为空列表。
  final List<Rule> originalRules;

  const AppendRulesState({required this.entries, required this.originalRules});

  @override
  List<Object?> get props => [entries, originalRules];

  AppendRulesState copyWith({List<AppendRuleEntry>? entries, List<Rule>? originalRules}) {
    return AppendRulesState(
      entries: entries ?? this.entries,
      originalRules: originalRules ?? this.originalRules,
    );
  }
}

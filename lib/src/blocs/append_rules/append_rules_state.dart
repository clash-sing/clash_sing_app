part of 'append_rules_cubit.dart';

/// 追加规则列表状态：本地规则索引、选中集合与订阅原始规则。
final class AppendRulesState extends Equatable {
  final List<int> indices;
  final List<int> selectedIndices;
  final List<Rule> rules;

  const AppendRulesState({
    required this.indices,
    required this.selectedIndices,
    required this.rules,
  });

  @override
  List<Object?> get props => [indices, selectedIndices, rules];

  AppendRulesState copyWith({
    List<int>? indices,
    List<int>? selectedIndices,
    List<Rule>? rules,
  }) {
    return AppendRulesState(
      indices: indices ?? this.indices,
      selectedIndices: selectedIndices ?? this.selectedIndices,
      rules: rules ?? this.rules,
    );
  }
}

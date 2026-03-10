import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:json_annotation/json_annotation.dart';

part 'append_rule.g.dart';

@JsonSerializable()
class AppendRule {
  int index;
  String name;
  dynamic value;
  AppendRuleTarget target;

  AppendRule({
    required this.index,
    required this.name,
    required this.value,
    required this.target,
  });

  factory AppendRule.fromJson(Map<String, dynamic> json) => _$AppendRuleFromJson(json);

  Map<String, dynamic> toJson() => _$AppendRuleToJson(this);
}
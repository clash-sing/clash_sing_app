import 'package:json_annotation/json_annotation.dart';

part 'appended_rule.g.dart';

@JsonSerializable()
class AppendedRule {
  String id;
  String value;
  String mode;

  AppendedRule({
    required this.id,
    required this.value,
    required this.mode,
  });

  factory AppendedRule.fromJson(Map<String, dynamic> json) => _$AppendedRuleFromJson(json);

  Map<String, dynamic> toJson() => _$AppendedRuleToJson(this);
}
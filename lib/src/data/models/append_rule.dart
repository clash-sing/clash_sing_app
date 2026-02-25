import 'package:json_annotation/json_annotation.dart';

part 'append_rule.g.dart';

@JsonSerializable()
class AppendRule {
  String id;
  String value;
  String mode;

  AppendRule({
    required this.id,
    required this.value,
    required this.mode,
  });

  factory AppendRule.fromJson(Map<String, dynamic> json) => _$AppendRuleFromJson(json);

  Map<String, dynamic> toJson() => _$AppendRuleToJson(this);
}
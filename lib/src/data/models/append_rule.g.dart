// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'append_rule.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AppendRule _$AppendRuleFromJson(Map<String, dynamic> json) => AppendRule(
  index: (json['index'] as num).toInt(),
  name: json['name'] as String,
  value: json['value'] as String,
  target: $enumDecode(_$AppendRuleTargetEnumMap, json['target']),
);

Map<String, dynamic> _$AppendRuleToJson(AppendRule instance) =>
    <String, dynamic>{
      'index': instance.index,
      'name': instance.name,
      'value': instance.value,
      'target': _$AppendRuleTargetEnumMap[instance.target]!,
    };

const _$AppendRuleTargetEnumMap = {
  AppendRuleTarget.direct: 'direct',
  AppendRuleTarget.reject: 'reject',
  AppendRuleTarget.match: 'match',
};

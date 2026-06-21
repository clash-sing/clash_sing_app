// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ip_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

IpModel _$IpModelFromJson(Map<String, dynamic> json) => IpModel(
  ip: json['ip'] as String,
  version: $enumDecode(_$IpVersionEnumMap, json['version']),
  countryCode: json['country_code'] as String?,
  city: json['city'] as String?,
);

Map<String, dynamic> _$IpModelToJson(IpModel instance) => <String, dynamic>{
  'ip': instance.ip,
  'version': _$IpVersionEnumMap[instance.version]!,
  'country_code': instance.countryCode,
  'city': instance.city,
};

const _$IpVersionEnumMap = {IpVersion.ipv4: 'ipv4', IpVersion.ipv6: 'ipv6'};

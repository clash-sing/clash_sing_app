import 'package:json_annotation/json_annotation.dart';

part 'ip_model.g.dart';

enum IpVersion {
  ipv4('IPv4'),
  ipv6('IPv6');

  const IpVersion(this.label);
  final String label;
}

@JsonSerializable()
class IpModel {
  final String ip;
  final IpVersion version;
  @JsonKey(name: 'country_code')
  final String? countryCode;
  final String? city;
  IpModel({
    required this.ip,
    required this.version,
    this.countryCode,
    this.city,
  });

  factory IpModel.fromJson(Map<String, dynamic> json) => _$IpModelFromJson(json);

  /// 根据 countryCode 生成国旗 emoji
  String? get flag {
    if (countryCode == null || countryCode!.length != 2) return null;
    return countryCode!.toUpperCase().split('').map((char) {
      return String.fromCharCode(0x1F1E6 + char.codeUnitAt(0) - 0x41);
    }).join('');
  }

  Map<String, dynamic> toJson() => _$IpModelToJson(this);
}

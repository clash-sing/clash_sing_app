import 'package:clash_sing_app/src/data/models/ip_model.dart';
export 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:dio/dio.dart';

class IpApi {
  IpApi({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static const _apis = [
    _ApiConfig(
      url: 'https://ipinfo.io/json',
      map: _mapIpInfo,
    ),
    _ApiConfig(
      url: 'https://ipapi.co/json',
      map: _mapIpApi,
    ),
  ];

  Future<IpModel> getIpInfo() async {
    DioException? lastError;
    for (final api in _apis) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(api.url);
        final json = api.map(response.data!);
        final ip = json['ip'] as String;
        return IpModel(
          ip: ip,
          version: _detectIpVersion(ip),
          countryCode: json['country_code'] as String?,
          city: json['city'] as String?,
        );
      } on DioException catch (e) {
        lastError = e;
        continue;
      }
    }
    throw lastError!;
  }

  /// 根据 ip 地址判断是 IPv4 还是 IPv6
  static IpVersion _detectIpVersion(String ip) {
    return ip.contains(':') ? IpVersion.ipv6 : IpVersion.ipv4;
  }

  // ipinfo.io 字段与 IpModel 一致，无需转换
  static Map<String, dynamic> _mapIpInfo(Map<String, dynamic> json) => {
    'ip': json['ip'],
    'country_code': json['country'],
    'city': json['city'],
  };

  // ipapi.co 的 country 字段名不同，需要转换
  static Map<String, dynamic> _mapIpApi(Map<String, dynamic> json) => json;
}

class _ApiConfig {
  const _ApiConfig({required this.url, required this.map});
  final String url;
  final Map<String, dynamic> Function(Map<String, dynamic>) map;
}

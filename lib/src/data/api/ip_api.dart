import 'dart:convert';
import 'dart:io' show HttpClient;

import 'package:clash_sing_app/src/data/models/ip_model.dart';
export 'package:clash_sing_app/src/data/models/ip_model.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 出口查询走哪里（[HttpClient.findProxy] 的写法）。
///
/// Windows「系统代理」模式下，App 自己的请求不看系统代理，直接发的话查到的是本机自己的 IP：
/// 连着时交给本机的代理端口，和浏览器走同一条路，查到的才是现在的出口。「Tun」模式的请求
/// 本来就进隧道，没连接时要查的就是本机自己的出口，都直接发。
String exitIpRoute({required bool connected}) {
  final settings = CsSettingsStorage();
  if (!connected || settings.proxyMode != ProxyMode.systemProxy) return 'DIRECT';
  return 'PROXY 127.0.0.1:${settings.effectiveMixedPort ?? settings.mixedPort}';
}

class IpApi {
  /// [route] 每次建立连接时问一次，见 [exitIpRoute]；不给时用 Dart 默认的走法。
  IpApi({Dio? dio, String Function()? route})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              // 这些 IP 查询站点在部分网络下会被丢包黑洞，Dio 的
              // BaseOptions 默认不设超时，请求会无限挂起、界面永远停在
              // 加载态：必须设明确上限。connectTimeout 只管 TCP 建连，
              // TLS/响应挂起由 receiveTimeout 兜底。
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
              headers: {
                'Accept': 'application/json',
                'User-Agent':
                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/89.0.4389.90 Safari/537.36',
              },
            ),
          ) {
    if (route != null) {
      _dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..findProxy = (_) => route(),
      );
    }
  }

  final Dio _dio;

  static const _apis = [
    _ApiConfig(url: 'https://api.ip.sb/geoip', map: _mapIpSb),
    _ApiConfig(url: 'https://ipinfo.io/json', map: _mapIpInfo),
    _ApiConfig(url: 'https://ipapi.co/json', map: _mapIpApi),
  ];

  Future<IpModel> getIpInfo() async {
    Object? lastError;
    for (final api in _apis) {
      debugPrint('[IpApi] ${api.url}');
      try {
        final srcResp = await _dio.get(
          api.url,
          // 不复用连接：连接中换了节点以后，空闲的旧连接可能还经上一个节点出去，
          // 查到的就是上一个节点的出口
          options: Options(persistentConnection: false),
        );
        Map<String, dynamic> json = {};
        if (srcResp.statusCode != 200) {
          continue;
        } else {
          if (srcResp.data is Map<String, dynamic>) {
            json = api.map(srcResp.data);
          } else {
            json = api.map(jsonDecode(srcResp.data));
          }
        }
        debugPrint('[IpApi] ${api.url}, ${json.toString()}');
        // final response = await _dio.get<Map<String, dynamic>>(api.url);
        // final json = api.map(response.data!);
        final ip = json['ip'] as String;
        return IpModel(
          ip: ip,
          version: _detectIpVersion(ip),
          countryCode: json['country_code'] as String?,
          city: json['city'] as String?,
        );
      } catch (e) {
        // 单个源失败就换下一个：不仅限 DioException，劫持页/挑战页
        // 返回的非 JSON 内容、字段缺失等解析异常同样要能回退。
        lastError = e;
        continue;
      }
    }
    throw lastError ?? StateError('所有 IP 查询源均不可用');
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

  // ipinfo.io 字段与 IpModel 一致，无需转换
  static Map<String, dynamic> _mapIpSb(Map<String, dynamic> json) => json;

  // ipapi.co 的 country 字段名不同，需要转换
  static Map<String, dynamic> _mapIpApi(Map<String, dynamic> json) => json;
}

class _ApiConfig {
  const _ApiConfig({required this.url, required this.map});
  final String url;
  final Map<String, dynamic> Function(Map<String, dynamic>) map;
}

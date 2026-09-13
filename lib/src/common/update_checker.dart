import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 对外发布门户(GitHub 公开仓库 clash-sing/clash_sing)的 Release 地址,
/// 「检查更新」引导用户跳转到此页面下载新版本安装包。
const String kReleasesPageUrl = 'https://github.com/clash-sing/clash_sing/releases';

/// GitHub API:最新一个 Release 的元数据(tag_name、assets 等)。
const String _latestReleaseApiUrl =
    'https://api.github.com/repos/clash-sing/clash_sing/releases/latest';

/// App 更新检查服务:拉取公开仓库的最新 Release tag,与本地版本比较。
class UpdateChecker {
  UpdateChecker._(this._dio);

  static final UpdateChecker _instance = UpdateChecker._(DioClient().dio);
  static UpdateChecker get instance => _instance;

  /// 仅供单元测试注入自定义 [Dio] 使用。
  UpdateChecker.forTest(Dio dio) : this._(dio);

  final Dio _dio;

  /// 当前 App 版本号(来自 pubspec.yaml,形如 "1.4.1",不含 build 号)。
  String get currentVersion => PubspecReader().version;

  /// 拉取最新 Release 的原始 tag(形如 "v1.4.1")。
  ///
  /// 网络失败、限流或响应缺少 tag_name 时抛出异常,由调用方决定提示方式。
  Future<String> fetchLatestTagName() async {
    final resp = await _dio.get<Map<String, dynamic>>(_latestReleaseApiUrl);
    final tag = parseLatestTagName(resp.data);
    if (tag == null) {
      throw const FormatException('release 响应中缺少有效的 tag_name');
    }
    return tag;
  }

  /// 是否存在比当前更新的版本。
  Future<bool> hasNewerVersion() async {
    final tag = await fetchLatestTagName();
    return compareVersions(stripTagPrefix(tag), currentVersion) > 0;
  }
}

/// 从 GitHub releases/latest 的 JSON 响应中解析 tag_name,无效时返回 null。
String? parseLatestTagName(Map<String, dynamic>? json) {
  final tag = json?['tag_name'];
  if (tag is! String || tag.trim().isEmpty) {
    return null;
  }
  return tag;
}

/// 去掉 tag 的 v/V 前缀("v1.4.1" → "1.4.1")。
String stripTagPrefix(String tag) =>
    (tag.startsWith('v') || tag.startsWith('V')) ? tag.substring(1) : tag;

/// 语义化版本号比较:a>b 返回正数,a<b 返回负数,相等返回 0。
///
/// 容错规则:
/// - 自动剥掉 v/V 前缀(直接传入 tag 也能得到正确结果);
/// - 忽略 "-" 后的预发布标识与 "+" 后的 build 号;
/// - 按 "." 分段后逐段以数字比较(1.10.0 > 1.9.0),段数不足一侧补零;
/// - 非数字段按 0 处理,脏输入不抛异常。
int compareVersions(String a, String b) {
  final segsA = _numericSegments(a);
  final segsB = _numericSegments(b);
  final len = segsA.length > segsB.length ? segsA.length : segsB.length;
  for (var i = 0; i < len; i++) {
    final x = i < segsA.length ? segsA[i] : 0;
    final y = i < segsB.length ? segsB[i] : 0;
    if (x != y) {
      return x.compareTo(y);
    }
  }
  return 0;
}

/// 提取版本号中的数字段("v1.4.1+73-beta" → [1, 4, 1])。
List<int> _numericSegments(String version) {
  final core = stripTagPrefix(version.trim()).split('+').first.split('-').first;
  return core.split('.').map((seg) => int.tryParse(seg.trim()) ?? 0).toList();
}

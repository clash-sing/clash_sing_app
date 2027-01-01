import 'dart:convert';
import 'dart:io' show Platform;

import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 从 pubspec 的 repository 字段推导发布门户的仓库基址。
///
/// repository 形如 "https://github.com/clash-sing/clash_sing_app.git",
/// 剥掉 .git 后缀与尾部斜杠后拼接 releases 路径。仓库地址以
/// pubspec.yaml 为单一事实来源,仓库改名只需改 repository 一处。
///
/// 注意隐含契约:repository 必须指向**公开并发布 Release 的仓库**。
/// 仓库不公开时,匿名访问 releases/latest 返回 404,检查更新会失败。
/// 已安装的旧版本仍从 clash-sing/clash-sing 检查更新,那边的 Release 要继续同步。
String get _repoBaseUrl =>
    PubspecReader().repository.replaceFirst(RegExp(r'\.git$'), '').replaceFirst(RegExp(r'/+$'), '');

/// 对外发布门户的 Release 页面,版本号从 GitHub 读到时,「检查更新」引导用户到此页面下载新版本安装包。
String get releasesPageUrl => '$_repoBaseUrl/releases';

/// releases/latest 网页端点:GitHub 会将其 302 重定向到
/// /releases/tag/版本号,从 Location 头即可解析最新 tag。
String get _latestReleasePageUrl => '$_repoBaseUrl/releases/latest';

/// 下载站上的最新版本号（`{"tag":"v1.4.1"}`），和安装包清单 manifest.json 一起更新，清单先换。
/// 国内访问 GitHub 不稳定，检查更新先读这里，读不到再读 GitHub。
const String siteVersionUrl = 'https://dl.clashsing.com/version.json';

/// 最新版本号，以及它是从下载站还是从 GitHub 读到的。
class LatestRelease {
  const LatestRelease(this.tag, {required this.fromSite});

  /// 原始 tag（形如 "v1.4.1"）。
  final String tag;

  final bool fromSite;

  /// 引导用户去哪个页面下载：能读到下载站的去官网下载页（安装包不经过 GitHub），
  /// 读不到下载站、从 GitHub 读到的去 [releasesPageUrl]。官网下载页只有中文和英文，[localeName] 是界面语言。
  String downloadPageUrl(String localeName) {
    if (!fromSite) return releasesPageUrl;
    return localeName.startsWith('en')
        ? 'https://clashsing.com/en/docs/download/'
        : 'https://clashsing.com/docs/download/';
  }
}

/// 检查更新请求的 User-Agent：只有 App 版本和平台，不带设备或安装的编号。
String updateCheckUserAgent({required String version, required String platform}) => 'ClashSing/$version ($platform)';

/// [updateCheckUserAgent] 里的平台名。
String currentUpdateCheckPlatform() {
  if (Platform.isAndroid) return TvDetectService.instance.isTv ? 'android-tv' : 'android';
  return Platform.operatingSystem;
}

/// 本地日期，形如 2026-01-02。
String localDayKey(DateTime time) =>
    '${time.year.toString().padLeft(4, '0')}-${time.month.toString().padLeft(2, '0')}-'
    '${time.day.toString().padLeft(2, '0')}';

/// 启动时的自动检查是否到期：同一个本地日只自动检查一次。[lastDay] 是上次自动检查成功的
/// [localDayKey]，没有记录时为 null。
bool autoUpdateCheckDue(String? lastDay, DateTime now) => lastDay != localDayKey(now);

/// App 更新检查服务:拉取公开仓库的最新 Release tag,与本地版本比较。
class UpdateChecker {
  UpdateChecker._(this._dio, {String Function()? userAgent})
    : _userAgent =
          userAgent ??
          (() => updateCheckUserAgent(version: PubspecReader().version, platform: currentUpdateCheckPlatform()));

  static final UpdateChecker _instance = UpdateChecker._(DioClient().dio);
  static UpdateChecker get instance => _instance;

  /// 仅供单元测试注入自定义 [Dio] 与 User-Agent 使用。
  UpdateChecker.forTest(Dio dio, {String Function()? userAgent}) : this._(dio, userAgent: userAgent);

  final Dio _dio;
  final String Function() _userAgent;

  /// 当前 App 版本号(来自 pubspec.yaml,形如 "1.4.1",不含 build 号)。
  String get currentVersion => PubspecReader().version;

  /// 拉取最新 Release：先读下载站的 [siteVersionUrl]，
  /// 读不到、不是 200 或内容不对时，再读 GitHub releases/latest 的跳转。
  /// 两边都失败时抛出异常,由调用方决定提示方式。
  Future<LatestRelease> fetchLatestRelease() async {
    try {
      return LatestRelease(await _fetchSiteTag(), fromSite: true);
    } catch (e) {
      AppLogger.w('下载站的 version.json 读取失败，改查 GitHub', error: e);
      return LatestRelease(await _fetchGitHubTag(), fromSite: false);
    }
  }

  /// 只要最新 Release 的原始 tag，见 [fetchLatestRelease]。
  Future<String> fetchLatestTagName() async => (await fetchLatestRelease()).tag;

  Future<String> _fetchSiteTag() async {
    final resp = await _dio.get<dynamic>(
      siteVersionUrl,
      options: Options(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        headers: {'User-Agent': _userAgent()},
        responseType: ResponseType.plain,
      ),
    );
    if (resp.statusCode != 200) {
      throw FormatException('version.json: HTTP ${resp.statusCode}');
    }
    final data = resp.data;
    final json = data is String ? jsonDecode(data) : data;
    final tag = json is Map ? json['tag'] : null;
    // 整串只能是版本号（可带 -预发布、+构建号）：弹窗会原样显示 tag，不能带别的文字
    if (tag is! String || !RegExp(r'^[vV]?\d+(\.\d+)*(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$').hasMatch(tag)) {
      throw FormatException('version.json: 没有可用的 tag: $data');
    }
    return tag;
  }

  /// 不走 GitHub API:其未认证限额仅 60 次/小时/IP,共享出口 IP 极易
  /// 触发 403 rate limit exceeded。改为请求 releases/latest 页面并读取
  /// 302 重定向的 Location 头,网页端点无 API 限额。
  /// 网络失败或无法解析时抛出异常。
  Future<String> _fetchGitHubTag() async {
    final resp = await _dio.get<dynamic>(
      _latestReleasePageUrl,
      options: Options(
        // 国内访问 GitHub 不稳定,设置明确超时上限避免无限挂起:
        // connectTimeout 只管 TCP 建连,TLS/响应挂起由 receiveTimeout 兜底
        // (BaseOptions 的 receiveTimeout 未配置,不设则此处也无上限)
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        // 不跟随重定向,直接读 302 的 Location 头解析 tag
        followRedirects: false,
        // Dio 默认把 3xx 当错误抛出,放行 2xx/3xx
        validateStatus: (status) => status != null && status >= 200 && status < 400,
      ),
    );
    final tag = parseTagFromReleaseRedirect(resp.headers.value('location'));
    if (tag == null) {
      throw FormatException(
        '无法从 releases/latest 重定向解析 tag: '
        '${resp.headers.value('location')}',
      );
    }
    return tag;
  }

  /// 是否存在比当前更新的版本。
  Future<bool> hasNewerVersion() async {
    final tag = await fetchLatestTagName();
    return compareVersions(stripTagPrefix(tag), currentVersion) > 0;
  }
}

/// 从 releases/latest 的 302 Location 头解析 tag。
/// 接受完整 URL 或相对路径(形如 .../releases/tag/v1.4.1),无法解析返回 null。
String? parseTagFromReleaseRedirect(String? location) {
  if (location == null) return null;
  final match = RegExp(r'/releases/tag/([^/?#]+)').firstMatch(location);
  return match?.group(1);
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

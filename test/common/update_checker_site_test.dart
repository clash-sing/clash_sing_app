import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// 检查更新先读下载站的 version.json，读不到再读 GitHub releases/latest 的跳转。
void main() {
  late Dio dio;
  late List<RequestOptions> requests;

  /// [site] 决定下载站那一次请求怎么回：返回 Response，或抛出 DioException。
  void answer(Object Function(RequestOptions o) site) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          requests.add(o);
          if (o.uri.toString() == siteVersionUrl) {
            final r = site(o);
            if (r is DioException) return h.reject(r);
            return h.resolve(r as Response);
          }
          // GitHub releases/latest：回 302，指向 v2.3.0
          h.resolve(
            Response(
              requestOptions: o,
              statusCode: 302,
              headers: Headers.fromMap({
                'location': [
                  'https://github.com/clash-sing/clash_sing_app/releases/tag/v2.3.0',
                ],
              }),
            ),
          );
        },
      ),
    );
  }

  UpdateChecker checker() =>
      UpdateChecker.forTest(dio, userAgent: () => 'ClashSing/2.4.0 (android)');

  setUp(() {
    dio = Dio();
    requests = [];
  });

  test('下载站正常：用下载站的版本号，不再请求 GitHub', () async {
    answer(
      (o) => Response(
        requestOptions: o,
        statusCode: 200,
        data: '{"tag":"v2.5.0"}',
      ),
    );

    expect(await checker().fetchLatestTagName(), 'v2.5.0');
    // 和清单 manifest.json 在同一个站点：发版和撤回时两份一起换
    expect(requests.map((o) => o.uri.toString()), ['https://dl.clashsing.com/version.json']);
  });

  test('下载站超时：回退到 GitHub 的跳转', () async {
    answer(
      (o) => DioException(
        requestOptions: o,
        type: DioExceptionType.connectionTimeout,
      ),
    );

    expect(await checker().fetchLatestTagName(), 'v2.3.0');
    expect(requests, hasLength(2));
    expect(requests.last.uri.toString(), endsWith('/releases/latest'));
  });

  test('下载站的 tag 在版本号后面还带别的文字：不用它，回退到 GitHub 的跳转', () async {
    // 弹窗会原样显示 tag：版本号后面的文字不能进弹窗
    answer(
      (o) => Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9 请到 example.com 下载"}'),
    );

    expect(await checker().fetchLatestTagName(), 'v2.3.0');
    expect(requests, hasLength(2));
  });

  test('下载站的 tag 带预发布或构建号：照常使用', () async {
    answer((o) => Response(requestOptions: o, statusCode: 200, data: '{"tag":"v2.5.0-beta.1+90"}'));

    expect(await checker().fetchLatestTagName(), 'v2.5.0-beta.1+90');
    expect(requests, hasLength(1));
  });

  test('下载站返回坏 JSON：回退到 GitHub 的跳转', () async {
    answer(
      (o) => Response(requestOptions: o, statusCode: 200, data: '<html>oops'),
    );

    expect(await checker().fetchLatestTagName(), 'v2.3.0');
    expect(requests, hasLength(2));
  });

  test('下载站的 tag 不像版本号：回退到 GitHub 的跳转', () async {
    answer(
      (o) => Response(requestOptions: o, statusCode: 200, data: '{"tag":""}'),
    );

    expect(await checker().fetchLatestTagName(), 'v2.3.0');
  });

  test('下载站回非 200：回退到 GitHub 的跳转', () async {
    answer(
      (o) => Response(requestOptions: o, statusCode: 404, data: 'not found'),
    );

    expect(await checker().fetchLatestTagName(), 'v2.3.0');
  });

  test('去哪里下载跟着版本号的来源走：下载站读到的去官网下载页，GitHub 读到的去 Releases', () async {
    var siteUp = true;
    answer(
      (o) => siteUp
          ? Response(requestOptions: o, statusCode: 200, data: '{"tag":"v2.5.0"}')
          : DioException(requestOptions: o, type: DioExceptionType.connectionTimeout),
    );

    final fromSite = await checker().fetchLatestRelease();
    expect(fromSite.tag, 'v2.5.0');
    expect(fromSite.downloadPageUrl('zh'), 'https://clashsing.com/docs/download/');
    expect(fromSite.downloadPageUrl('zh_Hant'), 'https://clashsing.com/docs/download/');
    expect(fromSite.downloadPageUrl('en'), 'https://clashsing.com/en/docs/download/');

    siteUp = false;
    final fromGitHub = await checker().fetchLatestRelease();
    expect(fromGitHub.tag, 'v2.3.0');
    expect(fromGitHub.downloadPageUrl('zh'), releasesPageUrl);
    expect(fromGitHub.downloadPageUrl('en'), releasesPageUrl);
  });

  test('下载站那次请求只带版本和平台的 User-Agent，没有查询参数，超时 5 秒', () async {
    answer(
      (o) => Response(
        requestOptions: o,
        statusCode: 200,
        data: '{"tag":"v2.5.0"}',
      ),
    );

    await checker().fetchLatestTagName();
    final site = requests.single;
    expect(site.headers['User-Agent'], 'ClashSing/2.4.0 (android)');
    expect(site.uri.query, isEmpty);
    expect(site.connectTimeout, const Duration(seconds: 5));
    expect(site.receiveTimeout, const Duration(seconds: 5));
  });

  group('updateCheckUserAgent', () {
    test('写成 ClashSing/<版本> (<平台>)', () {
      expect(
        updateCheckUserAgent(version: '2.4.0', platform: 'android-tv'),
        'ClashSing/2.4.0 (android-tv)',
      );
    });
  });

  group('自动检查每天最多一次', () {
    test('本地日期按年-月-日', () {
      expect(localDayKey(DateTime(2026, 1, 2, 23, 59)), '2026-01-02');
    });

    test('从没检查过：到期', () {
      expect(autoUpdateCheckDue(null, DateTime(2026, 1, 2, 8)), isTrue);
    });

    test('今天已经检查过：不到期', () {
      expect(
        autoUpdateCheckDue('2026-01-02', DateTime(2026, 1, 2, 23, 59)),
        isFalse,
      );
    });

    test('上次是昨天：到期', () {
      expect(
        autoUpdateCheckDue('2026-01-01', DateTime(2026, 1, 2, 0, 1)),
        isTrue,
      );
    });
  });
}

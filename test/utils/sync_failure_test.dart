import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart' show Locale;
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// 订阅更新失败的原因归成几类，界面上写中文的类别，不写英文原文。
void main() {
  final options = RequestOptions(path: 'https://example.com/sub');
  DioException dio(DioExceptionType type, {Object? error, int? status}) => DioException(
    requestOptions: options,
    type: type,
    error: error,
    response: status == null ? null : Response<dynamic>(requestOptions: options, statusCode: status),
  );

  test('超时', () {
    for (final type in [DioExceptionType.connectionTimeout, DioExceptionType.sendTimeout, DioExceptionType.receiveTimeout]) {
      expect(classifySyncFailure(dio(type)), SyncFailure.timeout);
    }
    expect(classifySyncFailure(TimeoutException('x')), SyncFailure.timeout);
    expect(classifySyncFailure(dio(DioExceptionType.unknown, error: TimeoutException('x'))), SyncFailure.timeout);
  });

  test('连不上服务器', () {
    expect(classifySyncFailure(dio(DioExceptionType.connectionError, error: const SocketException('Failed host lookup'))), SyncFailure.unreachable);
    expect(classifySyncFailure(dio(DioExceptionType.connectionError)), SyncFailure.unreachable);
    expect(classifySyncFailure(const SocketException('Connection refused')), SyncFailure.unreachable);
    expect(classifySyncFailure(dio(DioExceptionType.unknown, error: const SocketException('x'))), SyncFailure.unreachable);
    // 下载到一半连接断了
    const interrupted = HttpException('Connection closed while receiving data');
    expect(classifySyncFailure(interrupted), SyncFailure.unreachable);
    expect(classifySyncFailure(dio(DioExceptionType.unknown, error: interrupted)), SyncFailure.unreachable);
    // 连上了，但一直在重定向
    expect(
      classifySyncFailure(dio(DioExceptionType.unknown, error: const RedirectException('Redirect loop detected', []))),
      SyncFailure.other,
    );
  });

  test('证书问题：只有证书校验没过才算（握手被中断不算）', () {
    expect(classifySyncFailure(dio(DioExceptionType.badCertificate)), SyncFailure.certificate);
    // dio 把握手失败包成 unknown 类型
    expect(
      classifySyncFailure(
        dio(DioExceptionType.unknown, error: const HandshakeException('Handshake error in client (OS Error: CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate)')),
      ),
      SyncFailure.certificate,
    );
    expect(
      classifySyncFailure(
        dio(
          DioExceptionType.unknown,
          error: const HandshakeException('Handshake error in client', OSError('CERTIFICATE_VERIFY_FAILED: certificate has expired', 1)),
        ),
      ),
      SyncFailure.certificate,
    );
    expect(classifySyncFailure(const CertificateException('bad cert')), SyncFailure.certificate);
  });

  test('握手被中断、别的 TLS 错误：是连不上，不是证书问题（开「允许不安全连接」没有用）', () {
    expect(
      classifySyncFailure(dio(DioExceptionType.unknown, error: const HandshakeException('Connection terminated during handshake'))),
      SyncFailure.unreachable,
    );
    expect(classifySyncFailure(dio(DioExceptionType.connectionError, error: const TlsException('x'))), SyncFailure.unreachable);
    expect(classifySyncFailure(const TlsException('x')), SyncFailure.unreachable);
  });

  test('链接失效（4xx）和服务器出错（5xx）：边界', () {
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 400)), SyncFailure.linkInvalid);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 404)), SyncFailure.linkInvalid);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 403)), SyncFailure.linkInvalid);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 499)), SyncFailure.linkInvalid);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 500)), SyncFailure.serverError);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 502)), SyncFailure.serverError);
    expect(classifySyncFailure(dio(DioExceptionType.badResponse, status: 399)), SyncFailure.other);
  });

  test('429（请求太频繁）：链接没有失效，服务器也没有出错；写「请求太频繁」，下一步是重试', () {
    final failure = classifySyncFailure(dio(DioExceptionType.badResponse, status: 429));
    expect(syncFailedText(lookupS(const Locale('zh')), failure), '更新失败：请求太频繁');
    expect(syncFailedText(lookupS(const Locale('en')), failure), 'Update failed: too many requests');
    expect(syncFailureActionFor(failure), SyncFailureAction.retry);
  });

  test('转换响应超时也算超时', () {
    expect(classifySyncFailure(dio(DioExceptionType.transformTimeout)), SyncFailure.timeout);
  });

  test('内容不是订阅（解析失败）', () {
    expect(classifySyncFailure(const FormatException('Unexpected character')), SyncFailure.notSubscription);
    expect(classifySyncFailure(dio(DioExceptionType.unknown, error: const FormatException('x'))), SyncFailure.notSubscription);
    // 插件把解析时的各种错误包成 Exception，只能认它的文案
    expect(classifySyncFailure(Exception('Invalid base64 string')), SyncFailure.notSubscription);
    expect(classifySyncFailure(Exception('Invalid content')), SyncFailure.notSubscription);
    expect(classifySyncFailure(Exception("Error: type 'String' is not a subtype of type 'YamlMap'")), SyncFailure.notSubscription);
  });

  test('内容不是订阅：走真实的解析器（机场返回登录页、报错文本、空内容时）', () async {
    for (final body in [
      '<!DOCTYPE html><html><body>Please log in</body></html>',
      '<html>\n<head><title>Just a moment...</title></head></html>',
      'error: invalid token',
      'mixed-port: 7890\nmode: rule\n',
      '',
      '{"not": "closed"',
      'token is error',
    ]) {
      Object? thrown;
      try {
        await SingBoxConfigProvider.provide(body);
      } catch (e) {
        thrown = e;
      }
      expect(thrown, isNotNull, reason: '这段内容不该解析成功：$body');
      expect(classifySyncFailure(thrown!), SyncFailure.notSubscription, reason: '内容：$body，抛出：$thrown');
    }
  });

  test('类型错误不当成「内容不是订阅」：它也可能来自别处的代码', () {
    expect(classifySyncFailure(TypeError()), SyncFailure.other);
    // 认不出文案的普通 Exception 也不算
    expect(classifySyncFailure(Exception('something else')), SyncFailure.other);
  });

  test('订阅的链接是不是本地文件：file 地址和 Windows 盘符路径都算（和编辑页的判断一致）', () {
    expect(isLocalFileSubscription('file:///C:/subs/a.yaml'), isTrue);
    expect(isLocalFileSubscription(r'C:\subs\local.yaml'), isTrue);
    expect(isLocalFileSubscription('https://example.com/sub'), isFalse);
    expect(isLocalFileSubscription('not a link'), isFalse);
  });

  test('本地文件订阅内容不对：给「重试」（它的链接改不了；把文件改好以后再读一次就行）', () {
    expect(syncFailureActionFor(SyncFailure.notSubscription, localFile: true), SyncFailureAction.retry);
    expect(syncFailureActionFor(SyncFailure.linkInvalid, localFile: true), SyncFailureAction.retry);
    // 网址订阅不变
    expect(syncFailureActionFor(SyncFailure.notSubscription, localFile: false), SyncFailureAction.edit);
  });

  test('失败以后下一步做什么：重试有用的才给「重试」', () {
    // 网络一时的问题：再试一次
    for (final f in [SyncFailure.unreachable, SyncFailure.timeout, SyncFailure.serverError, SyncFailure.other, null]) {
      expect(syncFailureActionFor(f), SyncFailureAction.retry, reason: '$f');
    }
    // 链接本身不对：重试没有用，去改链接
    expect(syncFailureActionFor(SyncFailure.linkInvalid), SyncFailureAction.edit);
    expect(syncFailureActionFor(SyncFailure.notSubscription), SyncFailureAction.edit);
    // 证书校验没过：去这个订阅的编辑页，那里有它自己的「允许不安全连接」
    expect(syncFailureActionFor(SyncFailure.certificate), SyncFailureAction.certificate);
  });

  group('保存订阅失败时写在输入框下面的那一句', () {
    late S zh;
    setUpAll(() async => zh = await S.delegate.load(const Locale('zh')));

    test('写中文的原因类别', () {
      expect(saveFailedText(zh, SyncFailure.linkInvalid), '保存失败：链接失效');
      expect(saveFailedText(zh, SyncFailure.serverError), '保存失败：服务器出错');
      expect(saveFailedText(zh, SyncFailure.fileUnreadable), '保存失败：文件读不了');
    });

    test('连不上、超时：写清楚是服务器，下一步是检查网络', () {
      expect(saveFailedText(zh, SyncFailure.timeout), '服务器没有回应，检查网络后再试');
      expect(saveFailedText(zh, SyncFailure.unreachable), '连不上服务器，检查网络后再试');
    });

    test('拿到的内容里读不出节点（网页、登录页、空订阅、节点字段类型不对都是这样）：写事实和下一步；本地文件仍写「内容不是订阅」', () {
      expect(
        saveFailedText(zh, SyncFailure.notSubscription),
        '返回的内容里读不出节点，核对链接和套餐期限',
      );
      expect(saveFailedText(zh, SyncFailure.notSubscription, localFile: true), '保存失败：内容不是订阅');
    });

    test('订阅里的节点用不了：下一步是联系服务商；本地文件没有服务商可找，不写', () async {
      expect(saveFailedText(zh, SyncFailure.noUsableNodes), '保存失败：订阅里没有能用的节点，请联系服务商');
      expect(saveFailedText(zh, SyncFailure.nodesRejected), '保存失败：部分节点配置有错，请联系服务商');
      expect(saveFailedText(zh, SyncFailure.noUsableNodes, localFile: true), '保存失败：订阅里没有能用的节点');
      expect(saveFailedText(zh, SyncFailure.configRejected), '保存失败：订阅的配置有错，请联系服务商');
      expect(saveFailedText(zh, SyncFailure.configRejected, localFile: true), '保存失败：订阅的配置有错');
      final en = await S.delegate.load(const Locale('en'));
      expect(
        saveFailedText(en, SyncFailure.configRejected),
        'Couldn’t save: the subscription’s config has errors. Contact your provider',
      );
      expect(
        saveFailedText(en, SyncFailure.noUsableNodes),
        "Couldn’t save: no usable proxies in the subscription. Contact your provider",
      );
    });

    test('中文写得短：360 宽的手机上一行放得下（22 个字宽），证书那一句两行', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      // 数字和半角字符按 0.6 个字宽算
      double width(String text) => text.runes.fold(0, (w, r) => w + (r < 0x80 ? 0.6 : 1));
      final hant = await S.delegate.load(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      for (final l10n in [zh, hant]) {
        for (final text in [
          saveFailedText(l10n, SyncFailure.timeout),
          saveFailedText(l10n, SyncFailure.unreachable),
          saveFailedText(l10n, SyncFailure.notSubscription),
          saveFailedText(l10n, SyncFailure.noUsableNodes),
          saveFailedText(l10n, SyncFailure.nodesRejected),
          saveFailedText(l10n, SyncFailure.configRejected),
          saveFailedText(l10n, SyncFailure.nodeLink),
          for (final code in [400, 404, 410, 429, 502]) saveFailedText(l10n, SyncFailure.other, statusCode: code),
        ]) {
          expect(width(text), lessThanOrEqualTo(22), reason: text);
        }
        final certificate = saveFailedText(l10n, SyncFailure.certificate);
        expect(width(certificate), lessThanOrEqualTo(44), reason: certificate);
      }
      debugDefaultTargetPlatformOverride = null;
    });

    test('服务器明确拒绝（4xx）：写出状态码，下一步是重新复制订阅链接；429 是请求太频繁，下一步是等一会儿', () {
      String code(SyncFailure f, int status) => saveFailedText(zh, f, statusCode: status);
      expect(code(SyncFailure.linkInvalid, 404), '链接找不到（404），到服务商那里重新复制');
      expect(code(SyncFailure.linkInvalid, 410), '链接已失效（410），到服务商那里重新复制');
      expect(code(SyncFailure.linkInvalid, 401), '链接被拒绝访问（401），到服务商那里重新复制');
      expect(code(SyncFailure.linkInvalid, 403), '链接被拒绝访问（403），到服务商那里重新复制');
      expect(code(SyncFailure.linkInvalid, 400), '链接返回 400，到服务商那里重新复制');
      expect(code(SyncFailure.tooManyRequests, 429), '请求太频繁（429），过几分钟再试');
    });

    test('服务器出错（5xx）：写出状态码，下一步是过几分钟再试', () {
      expect(
        saveFailedText(zh, SyncFailure.serverError, statusCode: 502),
        '服务器出错（502），过几分钟再试',
      );
    });

    test('单个节点链接：说清楚是什么，下一步是填服务商给的订阅链接', () {
      expect(saveFailedText(zh, SyncFailure.nodeLink), '这是单个节点链接，请填服务商给的订阅链接');
    });

    test('英文与繁体也是完整的句子，带状态码', () async {
      final en = await S.delegate.load(const Locale('en'));
      final hant = await S.delegate.load(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      expect(
        saveFailedText(en, SyncFailure.linkInvalid, statusCode: 403),
        'Access denied (403). Copy the link again from your provider',
      );
      expect(saveFailedText(hant, SyncFailure.linkInvalid, statusCode: 404), '連結找不到（404），到服務商那裡重新複製');
      expect(
        saveFailedText(en, SyncFailure.notSubscription),
        'No proxies could be read from the response. Check the link and the plan expiry date',
      );
      expect(saveFailedText(hant, SyncFailure.notSubscription), '回傳的內容裡讀不出節點，核對連結和方案期限');
      for (final l10n in [en, hant]) {
        expect(saveFailedText(l10n, SyncFailure.timeout), l10n.saveFailedTimeout);
        expect(saveFailedText(l10n, SyncFailure.unreachable), l10n.saveFailedUnreachable);
        expect(saveFailedText(l10n, SyncFailure.notSubscription), l10n.saveFailedNoNodes);
        expect(saveFailedText(l10n, SyncFailure.nodeLink), l10n.saveFailedNodeLink);
        // 繁体继承简体：某句漏译时会回退成简体，上面的比较认不出来。
        for (final f in [SyncFailure.timeout, SyncFailure.unreachable, SyncFailure.notSubscription, SyncFailure.nodeLink]) {
          expect(saveFailedText(l10n, f), isNot(saveFailedText(zh, f)), reason: '$f');
        }
      }
      // 带状态码的几句：等于本语言自己的句子；繁体另外不能和简体一样（漏译回退成简体时会相同）。
      for (final l10n in [en, hant]) {
        expect(saveFailedText(l10n, SyncFailure.linkInvalid, statusCode: 410), l10n.saveFailedGone);
        expect(saveFailedText(l10n, SyncFailure.linkInvalid, statusCode: 403), l10n.saveFailedAccessDenied(403));
        expect(saveFailedText(l10n, SyncFailure.tooManyRequests, statusCode: 429), l10n.saveFailedTooManyRequests);
        expect(saveFailedText(l10n, SyncFailure.linkInvalid, statusCode: 400), l10n.saveFailedHttpStatus(400));
        expect(saveFailedText(l10n, SyncFailure.serverError, statusCode: 502), l10n.saveFailedServerError(502));
      }
      for (final (f, code) in [
        (SyncFailure.linkInvalid, 410),
        (SyncFailure.linkInvalid, 403),
        (SyncFailure.tooManyRequests, 429),
        (SyncFailure.linkInvalid, 400),
        (SyncFailure.serverError, 502),
      ]) {
        expect(saveFailedText(hant, f, statusCode: code), isNot(saveFailedText(zh, f, statusCode: code)), reason: '$code');
      }
    });

    test('原因不明：没有别的线索，带上原文的第一行（最多 80 个字符）；连原文也没有才只写「保存失败」', () {
      expect(saveFailedText(zh, SyncFailure.other), '保存失败');
      expect(saveFailedText(zh, null), '保存失败');
      expect(saveFailedText(zh, SyncFailure.other, detail: '  '), '保存失败');
      expect(saveFailedText(zh, SyncFailure.other, detail: 'Bad state: disk full\nstack line 1'), '保存失败：Bad state: disk full');
      final long = saveFailedText(zh, SyncFailure.other, detail: 'x' * 200);
      expect(long, '保存失败：${'x' * 80}…');
      // 认得出原因时不带原文
      expect(saveFailedText(zh, SyncFailure.linkInvalid, detail: 'SocketException: …'), '保存失败：链接失效');
    });

    test('证书问题：先核对日期和时间；服务商说可以，才跳过检查；安卓写「手机」，电脑写「设备」', () async {
      final hant = await S.delegate.load(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      final en = await S.delegate.load(const Locale('en'));
      for (final (l10n, steps) in [
        (zh, ['日期和时间', '服务商', zh.skipCertificateCheck]),
        (hant, ['日期和時間', '服務商', hant.skipCertificateCheck]),
        (en, ['date and time', en.skipCertificateCheck, 'only if your provider says']),
      ]) {
        final text = saveFailedText(l10n, SyncFailure.certificate);
        final at = [for (final s in steps) text.indexOf(s)];
        expect(at.first, greaterThan(0), reason: text);
        expect(at, orderedEquals([...at]..sort()), reason: text);
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(saveFailedText(zh, SyncFailure.certificate), contains('核对手机的日期和时间'));
      expect(saveFailedText(en, SyncFailure.certificate), contains('on this phone'));
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(saveFailedText(zh, SyncFailure.certificate), contains('核对设备的日期和时间'));
      expect(saveFailedText(en, SyncFailure.certificate), contains('on this device'));
      debugDefaultTargetPlatformOverride = null;
    });

    test('证书问题：是一句完整的话，指向下面这个订阅自己的「允许不安全连接」（不让人去开全局开关）；三种语言各是一句通顺的话', () async {
      final text = saveFailedText(zh, SyncFailure.certificate);
      expect(text, startsWith('证书问题'));
      expect(text, contains('下面的「允许不安全连接」'));
      // 不验证书是有代价的：要服务商说可以才开，不写成随手可做的一步
      expect(text, contains('服务商说可以不验证书，才开启'));
      final en = await S.delegate.load(const Locale('en'));
      final english = saveFailedText(en, SyncFailure.certificate);
      // 不是用读屏的分隔符把两段拼起来的：没有「, You」这种逗号后面大写的写法
      expect(english, isNot(contains(', You')));
      expect(english, contains(en.skipCertificateCheck));
      final hant = await S.delegate.load(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      expect(saveFailedText(hant, SyncFailure.certificate), contains(hant.skipCertificateCheck));
    });
  });

  test('文件读不了（本地文件订阅：文件不在了、没有权限）', () {
    expect(classifySyncFailure(const FileSystemException('Cannot open file', '/no/such')), SyncFailure.fileUnreadable);
    expect(classifySyncFailure(const PathNotFoundException('/no/such', OSError('No such file', 2))), SyncFailure.fileUnreadable);
    // 插件对不存在的本地文件抛的是普通的 Exception，只能认它的文案
    expect(classifySyncFailure(Exception('File not exists')), SyncFailure.fileUnreadable);
    // 文件不在了，重试有可能好（文件放回去了）；去改链接没有用（本地文件订阅不能改链接）
    expect(syncFailureActionFor(SyncFailure.fileUnreadable), SyncFailureAction.retry);
  });

  test('其它', () {
    expect(classifySyncFailure(StateError('boom')), SyncFailure.other);
    expect(classifySyncFailure(dio(DioExceptionType.cancel)), SyncFailure.other);
  });
}

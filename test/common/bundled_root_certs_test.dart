import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/common/bundled_root_certs.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// 一个资源都读不到。
class _MissingBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw FlutterError('Unable to load asset: "$key".');
}

/// 只给一份内容，不管问的是哪个资源。
class _PemBundle extends CachingAssetBundle {
  _PemBundle(this.pem);
  final String pem;

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(utf8.encode(pem));
}

/// 按资源名读仓库里的那个文件，和打包后读到的一样。
class _RepoBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(await File(key).readAsBytes());
}

/// 下面连真服务器的几条要用 openssl 现做证书。
bool _hasOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// 新装的 Windows 系统里只有少数几个根证书，Dart 只认系统里已经有的：
/// 随包的这一份补上缺的，校验规则一条都不变。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final bundled = File(BundledRootCerts.asset);

  group('随包的根证书文件', () {
    test('每一张都读得进信任列表，常见的签发机构都在', () {
      final pem = bundled.readAsStringSync();
      // 每张前面写着名字和 SHA-256 指纹：按指纹对证书本身，不只看名字在不在
      final entries = RegExp(
        r'^# (.+)\n# ((?:[0-9A-F]{2}:){31}[0-9A-F]{2})\n(-----BEGIN CERTIFICATE-----\n([\s\S]*?)-----END CERTIFICATE-----)$',
        multiLine: true,
      ).allMatches(pem).toList();

      expect(entries.length, greaterThan(100));
      expect(entries.length, '-----BEGIN CERTIFICATE-----'.allMatches(pem).length, reason: '有证书没写名字和指纹');
      expect(entries.length, RegExp(r'^# (?:[0-9A-F]{2}:){31}', multiLine: true).allMatches(pem).length, reason: '有指纹没有证书');
      expect(entries.map((e) => e[2]).toSet().length, entries.length, reason: '有重复的证书');
      for (final e in entries) {
        final der = base64.decode(e[4]!.replaceAll('\n', ''));
        expect('${sha256.convert(der)}', e[2]!.replaceAll(':', '').toLowerCase(), reason: e[1]);
        SecurityContext(withTrustedRoots: false).setTrustedCertificatesBytes(utf8.encode(e[3]!));
      }
      final names = entries.map((e) => e[1]!).toList();
      for (final name in ['ISRG Root X1', 'ISRG Root X2', 'GTS Root R4', 'GlobalSign Root R46', 'USERTrust ECC']) {
        expect(names, contains(startsWith(name)));
      }
    });

    test('只随 Windows 包', () {
      final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
      final entry = (pubspec['flutter']['assets'] as YamlList).whereType<YamlMap>().singleWhere(
        (e) => BundledRootCerts.asset.startsWith(e['path'] as String),
      );
      expect(entry['platforms'], ['windows']);
    });
  });

  group('开没开', () {
    late HttpOverrides? before;
    setUp(() {
      before = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() => HttpOverrides.global = before);

    test('不是 Windows 时什么都不改', () async {
      expect(await BundledRootCerts.install(isWindows: false), isFalse);
      expect(HttpOverrides.current, isNull);
    });

    test('Windows 上读仓库里的那一份，整份都装得上', () async {
      expect(await BundledRootCerts.install(isWindows: true, bundle: _RepoBundle()), isTrue);
      expect(HttpOverrides.current, isNotNull);
    });

    test('文件读不到时照旧用系统的，不挡启动', () async {
      expect(await BundledRootCerts.install(isWindows: true, bundle: _MissingBundle()), isFalse);
      expect(HttpOverrides.current, isNull);
    });

    test('文件里不是证书时照旧用系统的，不挡启动', () async {
      expect(await BundledRootCerts.install(isWindows: true, bundle: _PemBundle('坏的')), isFalse);
      expect(HttpOverrides.current, isNull);
    });
  });

  group('连真的 https 服务器', () {
    late Directory dir;
    late String caPem;
    late String otherCaPem;
    late HttpServer good;
    late HttpServer wrongHost;
    late HttpServer expired;
    late HttpOverrides? before;

    Future<void> openssl(List<String> args) async {
      final r = await Process.run('openssl', args, workingDirectory: dir.path);
      if (r.exitCode != 0) throw StateError('openssl ${args.first}: ${r.stderr}');
    }

    Future<void> makeCa(String name) => openssl([
      'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '30', '-subj', '/CN=$name', //
      '-config', 'ca.cnf', '-extensions', 'v3_ca', '-keyout', '$name.key', '-out', '$name.pem',
    ]);

    Future<void> makeLeaf(String name, String san, {String from = '', String to = ''}) async {
      File('${dir.path}/$name.ext').writeAsStringSync(
        'subjectAltName=$san\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\n',
      );
      await openssl([
        'req', '-new', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=$name', //
        '-config', 'ca.cnf', '-keyout', '$name.key', '-out', '$name.csr',
      ]);
      await openssl([
        'ca', '-batch', '-config', 'ca.cnf', '-cert', 'ca.pem', '-keyfile', 'ca.key', '-in', '$name.csr', //
        if (from.isNotEmpty) ...['-startdate', from, '-enddate', to] else ...['-days', '30'],
        '-notext', '-extfile', '$name.ext', '-out', '$name.pem',
      ]);
    }

    Future<HttpServer> serve(String name) async {
      final context = SecurityContext()
        ..useCertificateChain('${dir.path}/$name.pem')
        ..usePrivateKey('${dir.path}/$name.key');
      final server = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context);
      server.listen((r) => r.response
        ..write('ok')
        ..close(), onError: (_) {});
      return server;
    }

    setUpAll(() async {
      dir = Directory.systemTemp.createTempSync('root_certs');
      File('${dir.path}/ca.cnf').writeAsStringSync(
        '[req]\ndistinguished_name=dn\n[dn]\n[v3_ca]\nbasicConstraints=critical,CA:TRUE\n'
        'keyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n'
        '[ca]\ndefault_ca=d\n[d]\ndatabase=index.txt\nserial=serial\nnew_certs_dir=.\n'
        'default_md=sha256\npolicy=p\nunique_subject=no\n[p]\ncommonName=supplied\n',
      );
      File('${dir.path}/index.txt').writeAsStringSync('');
      File('${dir.path}/serial').writeAsStringSync('1000\n');
      await makeCa('ca');
      await makeCa('other');
      await makeLeaf('good', 'IP:127.0.0.1');
      await makeLeaf('wrong', 'DNS:example.com');
      await makeLeaf('expired', 'IP:127.0.0.1', from: '20200101000000Z', to: '20200201000000Z');
      caPem = File('${dir.path}/ca.pem').readAsStringSync();
      otherCaPem = File('${dir.path}/other.pem').readAsStringSync();
      good = await serve('good');
      wrongHost = await serve('wrong');
      expired = await serve('expired');
    });
    tearDownAll(() async {
      await Future.wait([good.close(force: true), wrongHost.close(force: true), expired.close(force: true)]);
      dir.deleteSync(recursive: true);
    });
    setUp(() {
      before = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() => HttpOverrides.global = before);

    Future<String> fetch(HttpServer server) async {
      final client = HttpClient();
      try {
        final response = await (await client.getUrl(Uri.parse('https://127.0.0.1:${server.port}/'))).close();
        return await utf8.decodeStream(response);
      } finally {
        client.close(force: true);
      }
    }

    test('系统不认识签发机构时连不上，装上随包的以后能连', () async {
      await expectLater(fetch(good), throwsA(isA<HandshakeException>()));
      expect(await BundledRootCerts.install(isWindows: true, bundle: _PemBundle(caPem)), isTrue);
      expect(await fetch(good), 'ok');
    });

    test('主机名对不上、过期、别的机构签的，照样拒绝', () async {
      expect(await BundledRootCerts.install(isWindows: true, bundle: _PemBundle(caPem)), isTrue);
      await expectLater(fetch(wrongHost), throwsA(isA<HandshakeException>()), reason: '主机名对不上');
      await expectLater(fetch(expired), throwsA(isA<HandshakeException>()), reason: '过期');
      expect(await BundledRootCerts.install(isWindows: true, bundle: _PemBundle(otherCaPem)), isTrue);
      await expectLater(fetch(good), throwsA(isA<HandshakeException>()), reason: '别的机构签的');
    });

    test('信任列表里已经有的再加一次不报错，后面的照样加上', () async {
      await BundledRootCerts.install(isWindows: true, bundle: _PemBundle('$otherCaPem$otherCaPem$caPem'));
      expect(await fetch(good), 'ok');
    });
  }, skip: _hasOpenssl() ? null : '要用 openssl 命令做证书，这台机器上没有');
}

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:clash_sing_app/src/desktop/windows_installer.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// App 内下载新版本：读下载站的清单、按架构选安装包、续传、核对 sha256。
/// 请求发到本机起的 HTTP 服务器，走真实的 Dio。
void main() {
  const tag = 'v9.9.9';
  const name = 'ClashSing-Android-$tag-arm64-v8a.apk';
  final apk = Uint8List.fromList(List.generate(300000, (i) => (i * 7) % 251));

  late HttpServer server;
  late Directory dir;
  late String base;

  /// 收到的请求：路径和 Range 头
  late List<(String, String?)> requests;

  /// 按路径应答；没有的回 404
  late Map<String, Future<void> Function(HttpRequest)> routes;

  Map<String, Object?> file(String fileName, {String? sha}) => {
    'name': fileName,
    'size': apk.length,
    'sha256': sha ?? sha256.convert(apk).toString(),
    'url': '$base/mirror/$fileName',
    'github_url': '$base/github/$fileName',
  };

  Map<String, Object?> manifest({String latest = tag, List<String> names = const [name], String? sha}) => {
    'latest': latest,
    'versions': [
      {
        'tag': tag,
        'files': [for (final n in names) file(n, sha: sha)],
      },
    ],
  };

  Future<void> Function(HttpRequest) json(Object? body) => (r) async {
    r.response.write(jsonEncode(body));
    await r.response.close();
  };

  /// 像下载站一样发文件，支持 Range
  Future<void> serveApk(HttpRequest r) async {
    final range = r.headers.value('range');
    final from = range == null ? 0 : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
    if (range != null) r.response.statusCode = HttpStatus.partialContent;
    r.response.contentLength = apk.length - from;
    r.response.add(Uint8List.sublistView(apk, from));
    await r.response.close();
  }

  /// 发到一半断开
  Future<void> Function(HttpRequest) cutAt(int bytes) => (r) async {
    final socket = await r.response.detachSocket(writeHeaders: false);
    socket.write('HTTP/1.1 200 OK\r\nContent-Length: ${apk.length}\r\n\r\n');
    socket.add(Uint8List.sublistView(apk, 0, bytes));
    await socket.flush();
    await socket.close();
    socket.destroy();
  };

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('app_updater_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    requests = [];
    routes = {'/manifest.json': json(manifest()), '/mirror/$name': serveApk, '/github/$name': serveApk};
    server.listen((r) async {
      requests.add((r.uri.path, r.headers.value('range')));
      final route = routes[r.uri.path];
      if (route != null) return route(r);
      r.response.statusCode = HttpStatus.notFound;
      await r.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  AppUpdater updater({String? abi = 'arm64-v8a'}) => AppUpdater(
    dio: Dio(),
    manifestUrl: '$base/manifest.json',
    abi: abi,
    cacheDir: () async => dir,
    userAgent: () => 'ClashSing/2.4.0 (android)',
    retryDelay: const Duration(milliseconds: 100),
  );

  Iterable<String> paths() => requests.map((r) => r.$1);

  test('下载好的文件和发布的一致，进度走到总大小', () async {
    final progress = <(int, int)>[];
    final out = await updater().download(tag, onProgress: (got, total) => progress.add((got, total)));
    expect(await out.readAsBytes(), apk);
    expect(progress.last, (apk.length, apk.length));
    expect(paths(), ['/manifest.json', '/mirror/$name']);
  });

  test('清单和安装包的请求都带检查更新的 User-Agent', () async {
    final agents = <String?>[];
    final inner = Map.of(routes);
    for (final path in inner.keys) {
      routes[path] = (r) {
        agents.add(r.headers.value('user-agent'));
        return inner[path]!(r);
      };
    }
    await updater().download(tag, onProgress: (_, _) {});
    expect(agents, ['ClashSing/2.4.0 (android)', 'ClashSing/2.4.0 (android)']);
  });

  test('只选和正在运行的架构一样的包，不拿 universal 代替', () async {
    routes['/manifest.json'] = json(
      manifest(names: ['ClashSing-Android-$tag-universal.apk', 'ClashSing-Android-$tag-armeabi-v7a.apk']),
    );
    await expectLater(updater().download(tag, onProgress: (_, _) {}), throwsFormatException);
    expect(paths(), ['/manifest.json']);
  });

  test('没有这个架构的安装包：失败', () async {
    await expectLater(updater(abi: null).download(tag, onProgress: (_, _) {}), throwsFormatException);
  });

  test('清单里的最新版不是要装的版本（还没同步，或这一版已撤回）：不下载', () async {
    routes['/manifest.json'] = json(manifest(latest: 'v9.9.8'));
    await expectLater(updater().download(tag, onProgress: (_, _) {}), throwsFormatException);
    expect(paths(), ['/manifest.json']);
  });

  test('下到一半断开：从断开的地方接着下', () async {
    var first = true;
    routes['/mirror/$name'] = (r) {
      if (!first) return serveApk(r);
      first = false;
      return cutAt(100000)(r);
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(requests.last, ('/mirror/$name', 'bytes=100000-'));
  });

  test('下载站不支持续传、又从头发：不会接在旧内容后面', () async {
    var first = true;
    routes['/mirror/$name'] = (r) async {
      if (first) {
        first = false;
        return cutAt(100000)(r);
      }
      r.response.contentLength = apk.length;
      r.response.add(apk);
      await r.response.close();
    };
    var most = 0;
    final out = await updater().download(tag, onProgress: (got, _) => most = max(most, got));
    expect(await out.readAsBytes(), apk);
    expect(most, apk.length, reason: '进度也从头算，不能超过总大小');
    expect(paths(), isNot(contains('/github/$name')));
  });

  test('下载站下不了：改从 GitHub 下', () async {
    routes.remove('/mirror/$name');
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), ['/manifest.json', '/mirror/$name', '/mirror/$name', '/github/$name']);
  });

  test('网络断一小会儿（例如从 Wi-Fi 切到移动数据）：隔一会儿再试，不马上把次数用完', () async {
    final sinceFirst = Stopwatch();
    Future<void> outage(HttpRequest r) async {
      sinceFirst.start();
      if (sinceFirst.elapsedMilliseconds >= 80) return serveApk(r);
      r.response.statusCode = HttpStatus.serviceUnavailable;
      await r.response.close();
    }

    routes['/mirror/$name'] = outage;
    routes['/github/$name'] = outage;
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
  });

  test('弱网下断了好几次，但每次都下到一些：一直从下载站接着下', () async {
    routes['/mirror/$name'] = (r) async {
      final range = r.headers.value('range');
      final from = range == null ? 0 : int.parse(RegExp(r'\d+').firstMatch(range)!.group(0)!);
      final to = min(from + 60000, apk.length);
      final socket = await r.response.detachSocket(writeHeaders: false);
      socket.write('HTTP/1.1 ${range == null ? '200 OK' : '206 Partial Content'}\r\n');
      socket.write('Content-Length: ${apk.length - from}\r\n\r\n');
      socket.add(Uint8List.sublistView(apk, from, to));
      await socket.flush();
      await socket.close();
      socket.destroy();
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), isNot(contains('/github/$name')));
  });

  test('下载站每次从头发、断开的位置忽远忽近：重下旧内容不算新内容，改从 GitHub 下', () async {
    var count = 0;
    routes['/mirror/$name'] = (r) {
      // 次数明显过多：发完整的，让下载结束，由下面的断言报错
      if (++count > 10) return serveApk(r);
      return cutAt(count.isOdd ? 100000 : 50000)(r);
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), ['/manifest.json', ...List.filled(3, '/mirror/$name'), '/github/$name'], reason: '一直在下载站重下同一段内容');
  });

  test('断开后要重连两次才接上，这样断了两回：仍从下载站下完', () async {
    final steps = ['cut', 'down', 'cut', 'down', 'ok'];
    routes['/mirror/$name'] = (r) async {
      final step = steps.removeAt(0);
      if (step == 'ok') return serveApk(r);
      final socket = await r.response.detachSocket(writeHeaders: false);
      if (step == 'cut') {
        final range = r.headers.value('range');
        final from = range == null ? 0 : int.parse(RegExp(r'\d+').firstMatch(range)!.group(0)!);
        socket.write('HTTP/1.1 ${range == null ? '200 OK' : '206 Partial Content'}\r\n');
        socket.write('Content-Length: ${apk.length - from}\r\n\r\n');
        socket.add(Uint8List.sublistView(apk, from, from + 60000));
        await socket.flush();
        await socket.close();
      }
      socket.destroy();
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), isNot(contains('/github/$name')));
  });

  test('读清单时网络断了一下（例如刚解锁，网络还没连上）：隔一会儿再试', () async {
    var left = 2;
    final ok = routes['/manifest.json']!;
    routes['/manifest.json'] = (r) async {
      if (left-- == 0) return ok(r);
      (await r.response.detachSocket(writeHeaders: false)).destroy();
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
  });

  test('清单第一次返回 404、再读就有了：隔一会儿再读，不算失败', () async {
    var asked = 0;
    final ok = routes['/manifest.json']!;
    routes['/manifest.json'] = (r) async {
      if (++asked > 1) return ok(r);
      r.response.statusCode = HttpStatus.notFound;
      await r.response.close();
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), ['/manifest.json', '/manifest.json', '/mirror/$name']);
  });

  test('清单一直读不到：失败', () async {
    routes['/manifest.json'] = (r) async => (await r.response.detachSocket(writeHeaders: false)).destroy();
    await expectLater(updater().download(tag, onProgress: (_, _) {}), throwsA(isA<DioException>()));
    expect(paths(), ['/manifest.json', '/manifest.json', '/manifest.json']);
  });

  test('下载站给的内容不对（例如上网认证页）：扔掉，改从 GitHub 下', () async {
    routes['/mirror/$name'] = (r) async {
      r.response.write('<html>login</html>');
      await r.response.close();
    };
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(requests.last, ('/github/$name', null), reason: '不能接在错的内容后面续传');
  });

  test('两边的内容都和清单的 sha256 对不上：失败，不留下文件', () async {
    routes['/manifest.json'] = json(manifest(sha: '0' * 64));
    await expectLater(updater().download(tag, onProgress: (_, _) {}), throwsFormatException);
    expect(paths(), ['/manifest.json', '/mirror/$name', '/mirror/$name', '/github/$name']);
    expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('下载站的内容不对、每次从头下都断开一次：重下旧内容不算新内容，最后失败', () async {
    routes['/manifest.json'] = json(manifest(sha: '0' * 64));
    var count = 0;
    routes['/mirror/$name'] = (r) async {
      // 次数明显过多：不再给内容，让下载结束，由下面的断言报错
      if (++count > 10) return (await r.response.detachSocket(writeHeaders: false)).destroy();
      return r.headers.value('range') == null ? cutAt(100000)(r) : serveApk(r);
    };
    await expectLater(updater().download(tag, onProgress: (_, _) {}), throwsFormatException);
    expect(paths(), ['/manifest.json', ...List.filled(3, '/mirror/$name'), '/github/$name'], reason: '一直在下载站重下同一段内容');
    expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('已经下好的（例如在安装界面点了取消）：不再下载', () async {
    await updater().download(tag, onProgress: (_, _) {});
    requests.clear();
    final out = await updater().download(tag, onProgress: (_, _) {});
    expect(await out.readAsBytes(), apk);
    expect(paths(), ['/manifest.json']);
  });

  test('开始下载时删掉别的版本留下的安装包', () async {
    final old = File('${dir.path}/update/ClashSing-Android-v9.9.8-arm64-v8a.apk');
    await old.create(recursive: true);
    await updater().download(tag, onProgress: (_, _) {});
    expect(old.existsSync(), isFalse);
  });

  test('取消：马上停下，不换别的地址', () async {
    final cancel = CancelToken();
    routes['/mirror/$name'] = (r) async {
      r.response.contentLength = apk.length;
      r.response.add(Uint8List.sublistView(apk, 0, 1000));
      await r.response.flush();
      cancel.cancel();
    };
    await expectLater(
      updater().download(tag, onProgress: (_, _) {}, cancelToken: cancel),
      throwsA(isA<DioException>().having(CancelToken.isCancel, '是取消', isTrue)),
    );
    expect(paths(), ['/manifest.json', '/mirror/$name']);
  });

  test('clearDownloads 删掉下载的安装包；没有时不报错', () async {
    final u = updater();
    await u.clearDownloads();
    final out = await u.download(tag, onProgress: (_, _) {});
    await u.clearDownloads();
    expect(out.existsSync(), isFalse);
  });

  group('Windows：安装包没有代码签名，来源靠发版时给 SHA256SUMS 做的签名核对', () {
    const exe = 'ClashSing-Windows-$tag-x64.exe';
    const exeSum = '/mirror/SHA256SUMS';
    const exeSig = '/mirror/SHA256SUMS.sig';
    final good = utf8.encode('签名');

    String sums(String fileName) => '${sha256.convert(apk)}  $fileName\n';

    Future<void> Function(HttpRequest) bytes(List<int> body) => (r) async {
      r.response.add(body);
      await r.response.close();
    };

    /// 签名只认「内容 + 签名」这一对，别的都不对
    late String signed;
    late List<String> started;
    AppUpdater windows() => AppUpdater(
      dio: Dio(),
      manifestUrl: '$base/manifest.json',
      cacheDir: () async => dir,
      userAgent: () => 'ClashSing/2.4.0 (windows)',
      retryDelay: const Duration(milliseconds: 10),
      verifySums: (content, signature) => utf8.decode(content) == signed && '$signature' == '$good',
      windowsInstaller: WindowsInstaller(
        start: (path, _) async {
          started.add(path);
          return (exitCode: Future.value(1));
        },
        isReady: () => false,
        quit: () async {},
      ),
    );

    setUp(() {
      started = [];
      signed = sums(exe);
      routes
        ..['/manifest.json'] = json(manifest(names: [name, exe]))
        ..['/mirror/$exe'] = serveApk
        ..['/github/$exe'] = serveApk
        ..[exeSum] = bytes(utf8.encode(signed))
        ..[exeSig] = bytes(good);
    });

    test('签名对得上：下载 x64 安装包', () async {
      final out = await windows().download(tag, onProgress: (_, _) {});
      expect(out.path, endsWith(exe));
      expect(await out.readAsBytes(), apk);
    });

    test('签名不对：不下载安装包', () async {
      routes[exeSig] = bytes(utf8.encode('假的'));
      await expectLater(windows().download(tag, onProgress: (_, _) {}), throwsFormatException);
      expect(paths(), isNot(contains('/mirror/$exe')));
      expect(paths(), isNot(contains('/github/$exe')));
    });

    test('签名对，但签的是旧版本的清单：不下载', () async {
      signed = sums('ClashSing-Windows-v9.9.8-x64.exe');
      routes[exeSum] = bytes(utf8.encode(signed));
      await expectLater(windows().download(tag, onProgress: (_, _) {}), throwsFormatException);
      expect(paths(), isNot(contains('/mirror/$exe')));
    });

    test('下载站清单里的 sha256 和签过名的不一样：不下载', () async {
      routes['/manifest.json'] = json(manifest(names: [exe], sha: 'a' * 64));
      await expectLater(windows().download(tag, onProgress: (_, _) {}), throwsFormatException);
      expect(paths(), isNot(contains('/mirror/$exe')));
    });

    test('下载站的安装包内容不对、GitHub 又连不上：说的是校验不符，不是没连上', () async {
      routes['/mirror/$exe'] = bytes(utf8.encode('假的安装包'));
      routes['/github/$exe'] = (r) async => (await r.response.detachSocket(writeHeaders: false)).destroy();
      await expectLater(
        windows().download(tag, onProgress: (_, _) {}),
        throwsA(isA<PackageMismatchException>()),
      );
      expect(paths(), contains('/github/$exe'));
    });

    test('分得清「内容不对」和「没连上」：前者是校验不符，后者是网络的异常', () async {
      routes[exeSig] = bytes(utf8.encode('假的'));
      await expectLater(
        windows().download(tag, onProgress: (_, _) {}),
        throwsA(isA<PackageMismatchException>()),
      );
      Future<void> drop(HttpRequest r) async => (await r.response.detachSocket(writeHeaders: false)).destroy();
      routes
        ..[exeSum] = drop
        ..['/github/SHA256SUMS'] = drop;
      await expectLater(windows().download(tag, onProgress: (_, _) {}), throwsA(isA<DioException>()));
    });

    test('下载站上还没有签名：从 GitHub 取', () async {
      routes
        ..remove(exeSig)
        ..['/github/SHA256SUMS'] = bytes(utf8.encode(signed))
        ..['/github/SHA256SUMS.sig'] = bytes(good);
      expect(await (await windows().download(tag, onProgress: (_, _) {})).exists(), isTrue);
      // 下载站上确实没有，不重复去要
      expect(paths().where((p) => p == exeSig), hasLength(1));
    });

    test('取签名时断了一下：再取一次，不算失败', () async {
      var asked = 0;
      routes[exeSig] = (r) async {
        if (++asked == 1) return (await r.response.detachSocket(writeHeaders: false)).destroy();
        return bytes(good)(r);
      };
      expect(await (await windows().download(tag, onProgress: (_, _) {})).exists(), isTrue);
      expect(paths(), isNot(contains('/github/SHA256SUMS')));
    });

    test('签名不对：不反复取同一份', () async {
      routes[exeSig] = bytes(utf8.encode('假的'));
      await expectLater(windows().download(tag, onProgress: (_, _) {}), throwsFormatException);
      expect(paths().where((p) => p == exeSig), hasLength(1));
    });

    test('核对过以后安装包被换掉：不启动', () async {
      final u = windows();
      final out = await u.download(tag, onProgress: (_, _) {});
      await u.install(out);
      expect(started, [out.path]);
      await out.writeAsBytes(utf8.encode('别的程序'));
      await expectLater(u.install(out), throwsFormatException);
      expect(started, hasLength(1));
    });
  });

  test('架构名和发布的安装包文件名一致', () {
    expect(apkAbi(Abi.androidArm64), 'arm64-v8a');
    expect(apkAbi(Abi.androidArm), 'armeabi-v7a');
    expect(apkAbi(Abi.androidX64), 'x86_64');
    expect(apkAbi(Abi.macosArm64), isNull);
  });
}

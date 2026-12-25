import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('有 BROWSABLE 的 intent-filter 时关掉 Flutter 自带的深链接', () {
    // 不关的话，网页打开的链接会被引擎当成 App 内的路由交给 GoRouter：App 已经在运行时
    // 一键导入被冲回主页；网页还能借 path 打开任意页面（例如在局域网开端口的 TV 网页导入）。
    // 一键导入只走 ImportLinkService。
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.intent.category.BROWSABLE'));
    expect(
      RegExp(r'android:name="flutter_deeplinking_enabled"\s+android:value="false"').hasMatch(manifest),
      isTrue,
    );
  });

  test('一键导入的每个 intent-filter 只有一种动作：系统不会把 scheme 和别家的动作拼在一起交过来', () {
    // 同一个 intent-filter 里的几行 <data> 会交叉组合（sing-box://install-config 也算匹配），
    // 交过来以后 Dart 认不出，用户只看到 App 切到前台
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final filters = RegExp(r'<intent-filter>(.*?)</intent-filter>', dotAll: true)
        .allMatches(manifest)
        .map((m) => m.group(1)!)
        .where((f) => f.contains('android.intent.category.BROWSABLE'))
        .toList();
    expect(filters, isNotEmpty);
    final pairs = <String>{};
    for (final f in filters) {
      final data = RegExp(r'<data android:scheme="([^"]+)" android:host="([^"]+)"/>').allMatches(f).toList();
      final hosts = data.map((m) => m.group(2)).toSet();
      expect(hosts, hasLength(1), reason: f);
      pairs.addAll(data.map((m) => '${m.group(1)}://${m.group(2)}'));
    }
    expect(pairs, {'clash://install-config', 'clashmeta://install-config', 'sing-box://import-remote-profile'});
  });

  test('网页和别的 App 打开的链接先进中转的 ImportLinkActivity，不直接进 MainActivity', () {
    // 对方不带 FLAG_ACTIVITY_NEW_TASK 打开链接时，接链接的 Activity 建在对方的任务里。
    // MainActivity 直接接的话会在那里再起一个 MainActivity 和第二个 Flutter 引擎；
    // 中转的那个加上 NEW_TASK 交给 App 自己任务里的 MainActivity
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activities = {
      for (final m in RegExp(r'<activity\s+android:name="([^"]+)"(.*?)</activity>', dotAll: true).allMatches(manifest))
        m.group(1)!: m.group(2)!,
    };
    expect(activities['.MainActivity'], isNot(contains('android.intent.category.BROWSABLE')));
    expect(activities['.ImportLinkActivity'], contains('android.intent.category.BROWSABLE'));
  });

  test('去掉 ML Kit 的 CCT 后端注册：扫码不再向 firebaselogging 发使用统计', () {
    // mobile_scanner 在安卓上用 bundled 的 ML Kit 识别，识别在本机完成；ML Kit 另外经
    // Google datatransport 的 CCT 后端把使用统计发到 firebaselogging.googleapis.com。
    // 后端靠 TransportBackendDiscovery 服务上的 meta-data 注册，去掉以后新产生的统计在
    // 排队之前就被丢掉，不发请求，识别不受影响。
    // 这里只检查源 manifest；合并后的结果要看构建产物（合并后的 manifest 里不应再有 CctBackendFactory）
    // 先去掉 XML 注释：被注释掉的规则不生效，不能算数
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    expect(manifest, contains('xmlns:tools="http://schemas.android.com/tools"'));
    final service = RegExp(r'<service\b([^>]*[^/>])>(.*?)</service>', dotAll: true)
        .allMatches(manifest)
        .singleWhere(
          (m) => m.group(1)!.contains(
            'android:name="com.google.android.datatransport.runtime.backends.TransportBackendDiscovery"',
          ),
        );
    // 只去掉 CCT 后端的注册，服务本身留着：服务上不写 tools:node（remove、removeAll、replace 都会去掉或换掉节点）
    expect(service.group(1), isNot(contains('tools:node')));
    final cct = RegExp(r'<meta-data\b[^>]*>')
        .allMatches(service.group(2)!)
        .map((m) => m.group(0)!)
        .singleWhere((tag) => tag.contains('android:name="backend:com.google.android.datatransport.cct.CctBackendFactory"'));
    expect(cct, contains('tools:node="remove"'));
  });

  test('App 内更新：系统安装界面读得到 update/ 下的安装包，别的 App 打不开这个 provider', () {
    // 目录和 app_updater.dart 一致，authority 和 MainActivity.kt 一致
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.REQUEST_INSTALL_PACKAGES'));
    final provider = RegExp(r'<provider\b(.*?)</provider>', dotAll: true).firstMatch(manifest)!.group(1)!;
    expect(provider, contains(r'android:authorities="${applicationId}.update"'));
    expect(provider, contains('android:exported="false"'));
    expect(
      File('android/app/src/main/res/xml/update_paths.xml').readAsStringSync(),
      contains('<cache-path name="update" path="update/" />'),
    );
  });

  test('后台更新订阅的任务在单独的进程里跑：做完就结束，不和界面、内核共用', () {
    // 和界面同一个进程时，会有两个 Flutter 引擎同时打开数据库；和内核（:remote）同一个进程时，
    // 做完以后结束进程会断开 VPN
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    final job = RegExp(r'<service[^>]*android:name="\.SubscriptionUpdateJob"[^>]*>').firstMatch(manifest)?.group(0);
    expect(job, isNotNull);
    expect(job, contains('android:process=":update"'));
    expect(job, contains('android:permission="android.permission.BIND_JOB_SERVICE"'));
  });
}

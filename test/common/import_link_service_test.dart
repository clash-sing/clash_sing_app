import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:clash_sing_app/src/common/import_link_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/tv_mode_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/import_link');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// 原生侧：Dart 来取之前收到的链接，按到达顺序（取一次就清掉）
  void mockNative(List<String> Function() take) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'takeImportLink') return take();
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  /// 原生侧在 App 运行时推来一个链接
  Future<void> pushFromNative(Object? link) async {
    final data = const StandardMethodCodec().encodeMethodCall(MethodCall('importLink', link));
    await messenger.handlePlatformMessage(channel.name, data, (_) {});
  }

  String link(String path, {String scheme = 'clash'}) => scheme == 'sing-box'
      ? 'sing-box://import-remote-profile?url=https%3A%2F%2Fexample.com%2F$path'
      : '$scheme://install-config?url=https%3A%2F%2Fexample.com%2F$path';

  testWidgets('启动 App 的是一键导入链接：画完一帧后交给 open', (tester) async {
    mockNative(() => ['clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=node']);
    final opened = <ImportLink>[];
    await ImportLinkService.forTest(channel).start(opened.add);
    expect(opened, isEmpty, reason: '导航还没画出来之前不打开');
    await tester.pump();
    expect(opened, [(url: 'https://example.com/sub', name: 'node')]);
  });

  testWidgets('电视上不接一键导入：启动时排着的和运行时推来的都不打开', (tester) async {
    // 添加页是手机的界面，遥控器的方向键进了链接输入框就出不来，走不到「保存」；电视加订阅走网页导入
    await setTvMode(true);
    addTearDown(resetTvMode);
    var taken = 0;
    mockNative(() {
      taken++;
      return [link('sub')];
    });
    final opened = <ImportLink>[];
    await ImportLinkService.forTest(channel).start(opened.add);
    await pushFromNative(link('other'));
    await pushFromNative(link('third'));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '不打开就不用等下一帧');
    await tester.pump();
    expect(opened, isEmpty);
    expect(taken, 1, reason: '照常取走原生侧排着的链接：不取的话原生侧一直排着，之后来的也都堆在那里');
  });

  testWidgets('启动时没有链接、或链接认不出来：不打开任何东西', (tester) async {
    for (final raw in [<String>[], ['clash://other?url=https%3A%2F%2Fexample.com'], ['https://example.com/sub']]) {
      mockNative(() => raw);
      final opened = <ImportLink>[];
      await ImportLinkService.forTest(channel).start(opened.add);
      await tester.pump();
      expect(opened, isEmpty, reason: '$raw');
    }
  });

  testWidgets('App 运行时收到的链接同样交给 open，认不出来的丢掉', (tester) async {
    mockNative(() => []);
    final opened = <ImportLink>[];
    await ImportLinkService.forTest(channel).start(opened.add);
    await pushFromNative('${link('sub', scheme: 'sing-box')}#a');
    await pushFromNative('sing-box://import-remote-profile?url=ftp%3A%2F%2Fexample.com%2Fsub');
    await tester.pump();
    expect(opened, [(url: 'https://example.com/sub', name: 'a')]);
  });

  testWidgets('冷启动时先后来了两条：一个都还没显示，只打开后到的那条；之后来的照常打开', (tester) async {
    mockNative(() => [link('first')]);
    final service = ImportLinkService.forTest(channel);
    final opened = <String>[];
    final starting = service.start((link) => opened.add(link.url));
    // 原生侧在 Dart 取走启动链接之前就推来了第二条
    await pushFromNative(link('second'));
    await starting;
    await tester.pump();
    await pushFromNative(link('third'));
    await tester.pump();
    expect(opened, ['https://example.com/second', 'https://example.com/third']);
  });

  testWidgets('Dart 来取之前原生侧已经收到好几条：只打开最后一条认得出来的', (tester) async {
    mockNative(
      () => [link('a'), '${link('b', scheme: 'sing-box')}#%FF', 'clash://install-config', link('c')],
    );
    final opened = <String>[];
    await ImportLinkService.forTest(channel).start((link) => opened.add(link.url));
    await tester.pump();
    expect(opened, ['https://example.com/c']);
  });

  testWidgets('排着的最后一条认不出来：打开它前面认得出来的那条', (tester) async {
    mockNative(() => [link('a'), '${link('b', scheme: 'sing-box')}#%FF', 'clash://install-config']);
    final opened = <ImportLink>[];
    await ImportLinkService.forTest(channel).start(opened.add);
    await tester.pump();
    expect(opened, [(url: 'https://example.com/b', name: null)]);
  });

  testWidgets('App 运行时同一帧里推来两条：只打开后一条（导航还没重建，两条都打开会叠成两页）', (tester) async {
    mockNative(() => []);
    final opened = <String>[];
    await ImportLinkService.forTest(channel).start((link) => opened.add(link.url));
    await tester.pump();
    await pushFromNative(link('a'));
    await pushFromNative(link('b'));
    await tester.pump();
    expect(opened, ['https://example.com/b']);
    // 下一帧再来的照常打开
    await pushFromNative(link('c'));
    await tester.pump();
    expect(opened, ['https://example.com/b', 'https://example.com/c']);
  });

  testWidgets('原生侧没有这条通道（Android 以外）：不抛异常', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw MissingPluginException());
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final opened = <ImportLink>[];
    await ImportLinkService.forTest(channel).start(opened.add);
    await tester.pump();
    expect(opened, isEmpty);
  });
}

import 'dart:async';

import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(appMethodChannel);

  setUp(() {
    CsSettingsStorage.mockInit();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getLauncherApps') {
            return [
              {
                'appName': '应用A',
                'packageName': 'com.example.a',
                'firstInstallTime': 1,
                'isSystemApp': false,
              },
              {
                'appName': '应用B',
                'packageName': 'com.example.b',
                'firstInstallTime': 2,
                'isSystemApp': true,
              },
            ];
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<SplitTunnelingCubit> createLoaded() async {
    final cubit = SplitTunnelingCubit();
    addTearDown(cubit.close);
    await pumpEventQueue();
    return cubit;
  }

  for (final fails in [false, true]) {
    test('应用列表读取中就离开这一页，读${fails ? '失败' : '完'}以后不再改状态', () async {
      final reply = Completer<List<Object?>>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) => reply.future,
      );
      final cubit = SplitTunnelingCubit();
      final loaded = cubit.load();
      await cubit.close();
      fails ? reply.completeError(PlatformException(code: 'x')) : reply.complete(const []);
      await expectLater(loaded, completes);
    });
  }

  test('重试读取期间「清空」不起作用：读完以后名单和看到的一样', () async {
    final cubit = await createLoaded();
    cubit.updateMode(SplitTunnelingMode.values.last);
    cubit.selectAll(['com.example.a']);
    final loading = cubit.load();
    expect(cubit.state.isLoading, isTrue);
    cubit.clearSelection();
    expect(cubit.state.selectedPackages, {'com.example.a'}, reason: '读取中不能清空');
    await loading;
    expect(cubit.state.selectedPackages, {'com.example.a'});
  });

  test('load 读取应用列表与持久化模式', () async {
    final cubit = await createLoaded();

    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.appList, hasLength(2));
    expect(cubit.state.appList.first.packageName, 'com.example.a');
    expect(cubit.state.mode, SplitTunnelingMode.off);
  });

  test('应用列表读不到：已保存的方式和名单照样读出来（这时点保存不会把它们冲成「关闭」和空名单）', () async {
    CsSettingsStorage().setAppList(['com.example.a'], SplitTunnelingMode.whitelist.value);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'unavailable'),
    );
    final cubit = SplitTunnelingCubit();
    await cubit.load();
    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.failed, isTrue);
    expect(cubit.state.mode, SplitTunnelingMode.whitelist);
    expect(cubit.state.selectedPackages, {'com.example.a'});
    await cubit.close();
  });

  test('toggleApp 增删选中项', () async {
    final cubit = await createLoaded();

    cubit.toggleApp('com.example.a');
    expect(cubit.state.selectedPackages, {'com.example.a'});

    cubit.toggleApp('com.example.a');
    expect(cubit.state.selectedPackages, isEmpty);
  });

  test('updateMode 切换模式并载入该模式的已选列表', () async {
    CsSettingsStorage().setAppList(['com.example.b'], SplitTunnelingMode.whitelist.value);
    // setAppList 会把方式一起写掉，所以最后才写打开时的方式
    CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.off.value);
    final cubit = await createLoaded();

    cubit.updateMode(SplitTunnelingMode.whitelist);

    expect(cubit.state.mode, SplitTunnelingMode.whitelist);
    expect(cubit.state.selectedPackages, {'com.example.b'});
  });

  test('再点一次当前的方式：不重新读已保存的名单，没保存的勾选留着', () async {
    CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.whitelist.value);
    CsSettingsStorage().setAppList(['com.example.a'], SplitTunnelingMode.whitelist.value);
    final cubit = await createLoaded();
    cubit.toggleApp('com.example.b');
    expect(cubit.state.selectedPackages, {'com.example.a', 'com.example.b'});

    cubit.updateMode(SplitTunnelingMode.whitelist);
    expect(cubit.state.selectedPackages, {'com.example.a', 'com.example.b'});
  });

  test('应用列表还没读完时选的方式不算数（读完会按已保存的覆盖回去，看上去像选了又被改掉）', () async {
    final cubit = SplitTunnelingCubit();
    addTearDown(cubit.close);
    expect(cubit.state.isLoading, isTrue);
    cubit.updateMode(SplitTunnelingMode.blacklist);
    expect(cubit.state.mode, isNot(SplitTunnelingMode.blacklist));
    await pumpEventQueue();
    expect(cubit.state.isLoading, isFalse);
    cubit.updateMode(SplitTunnelingMode.blacklist);
    expect(cubit.state.mode, SplitTunnelingMode.blacklist);
  });

  group('已选的应用排在最前面', () {
    void mockApps(List<String> names) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'getLauncherApps'
            ? [
                for (final n in names)
                  {'appName': n, 'packageName': n, 'firstInstallTime': 1, 'isSystemApp': false},
              ]
            : null,
      );
    }

    List<String> order(SplitTunnelingCubit cubit) => [for (final a in cubit.state.appList) a.packageName];

    test('打开时：已保存的排前面，两部分各自保持原来的顺序', () async {
      mockApps(['a', 'b', 'c', 'd', 'e']);
      CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.whitelist.value);
      CsSettingsStorage().setAppList(['d', 'b'], SplitTunnelingMode.whitelist.value);
      expect(order(await createLoaded()), ['b', 'd', 'a', 'c', 'e']);
    });

    test('换方式：按那一种方式的名单重新排，不受前一种影响', () async {
      mockApps(['a', 'b', 'c', 'd', 'e']);
      CsSettingsStorage().setAppList(['d', 'e'], SplitTunnelingMode.whitelist.value);
      CsSettingsStorage().setAppList(['c'], SplitTunnelingMode.blacklist.value);
      // setAppList 会把方式一起写掉，所以最后才写打开时的方式
      CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.whitelist.value);
      final cubit = await createLoaded();
      expect(order(cubit), ['d', 'e', 'a', 'b', 'c']);
      cubit.updateMode(SplitTunnelingMode.blacklist);
      expect(order(cubit), ['c', 'a', 'b', 'd', 'e']);
    });

    test('勾选、取消、全选、清空：都不换位置（正在点的那一行不会从手指下跳走）', () async {
      mockApps(['a', 'b', 'c']);
      CsSettingsStorage().setPerAppProxyMode(SplitTunnelingMode.whitelist.value);
      CsSettingsStorage().setAppList(['b'], SplitTunnelingMode.whitelist.value);
      final cubit = await createLoaded();
      const opened = ['b', 'a', 'c'];
      cubit.toggleApp('c');
      expect(order(cubit), opened);
      cubit.toggleApp('b');
      expect(order(cubit), opened);
      cubit.selectAll(['a', 'b', 'c']);
      expect(order(cubit), opened);
      cubit.clearSelection();
      expect(order(cubit), opened);
    });
  });

  test('save 把当前选中项写入对应模式', () async {
    final cubit = await createLoaded();
    cubit.updateMode(SplitTunnelingMode.blacklist);
    cubit.toggleApp('com.example.a');

    cubit.save();

    expect(
      CsSettingsStorage().getAppList(SplitTunnelingMode.blacklist.value),
      ['com.example.a'],
    );
  });

  test('selectAll 把给出的应用都选上（已选的保留）；clearSelection 全部取消', () async {
    final cubit = await createLoaded();
    cubit.toggleApp('com.example.x');
    cubit.selectAll(['com.example.a', 'com.example.b']);
    expect(cubit.state.selectedPackages, {'com.example.x', 'com.example.a', 'com.example.b'});
    cubit.clearSelection();
    expect(cubit.state.selectedPackages, isEmpty);
  });

  test('来一个图标只更新那一行：不动页面的状态，同一个应用只读一次', () async {
    var asked = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'getAppIcon') return <Object?>[];
      asked++;
      return Uint8List.fromList([(call.arguments as Map)['package'] == 'com.example.a' ? 1 : 2]);
    });
    final cubit = await createLoaded();
    final states = <SplitTunnelingState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);
    final a = cubit.iconOf('com.example.a');
    final b = cubit.iconOf('com.example.b');
    cubit.iconOf('com.example.a');
    expect(a.value, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(a.value, [1]);
    expect(b.value, [2]);
    expect(asked, 2);
    expect(states, isEmpty);
  });

  test('没读到以后重试：先回到正在读，读到了就列出来；这中间改过的方式留着', () async {
    var broken = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (broken) throw PlatformException(code: 'unavailable');
      return [
        {'appName': '应用A', 'packageName': 'com.example.a', 'firstInstallTime': 1, 'isSystemApp': false},
      ];
    });
    final cubit = await createLoaded();
    expect(cubit.state.failed, isTrue);
    cubit.updateMode(SplitTunnelingMode.blacklist);
    broken = false;
    final retry = cubit.load();
    expect(cubit.state.isLoading, isTrue);
    expect(cubit.state.failed, isFalse);
    await retry;
    expect(cubit.state.appList.single.packageName, 'com.example.a');
    expect(cubit.state.mode, SplitTunnelingMode.blacklist);
  });
}

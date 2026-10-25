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

  test('load 读取应用列表与持久化模式', () async {
    final cubit = await createLoaded();

    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.appList, hasLength(2));
    expect(cubit.state.appList.first.packageName, 'com.example.a');
    expect(cubit.state.mode, SplitTunnelingMode.off);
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
    final cubit = await createLoaded();

    cubit.updateMode(SplitTunnelingMode.whitelist);

    expect(cubit.state.mode, SplitTunnelingMode.whitelist);
    expect(cubit.state.selectedPackages, {'com.example.b'});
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
}

import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_sing_box/flutter_sing_box_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import 'desktop_home_rig.dart';

/// 内核文件没有写成的插件：[free] 之后再写一次才写得成。
class _FullDisk extends FlutterSingBoxPlatform {
  bool free = false;
  String? error = 'kernel files not written: sing-box.exe';
  int starts = 0;

  @override
  String? get kernelFilesError => error;

  @override
  Future<void> retryKernelFiles() async {
    if (free) error = null;
  }

  @override
  Future<void> startVpn() async => starts++;

  @override
  Stream<ProxyState> get proxyStateStream => Stream.value(ProxyStopped(errMessage: error));

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();
}

/// Windows 上内核文件写不进去时：不能用旧内核或者只写了一半的文件连接。
void main() {
  late _FullDisk plugin;
  late FlutterSingBoxPlatform previous;
  late int checks;

  setUp(() async {
    SettingsStorage.mockInit();
    CoreStorage.mockInit();
    CsSettingsStorage.mockInit();
    previous = FlutterSingBoxPlatform.instance;
    plugin = _FullDisk();
    FlutterSingBoxPlatform.instance = plugin;
    checks = 0;
    freshGate = () async => checks++;
    writeSelected = () async {};
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  });

  tearDown(() async {
    FlutterSingBoxPlatform.instance = previous;
    freshGate = ensureSubscriptionFresh;
    writeSelected = MergeSingboxConfig.refreshSelected;
    debugDefaultTargetPlatformOverride = null;
    await sl.reset();
  });

  testWidgets('点连接：再写一次，写不成就不启动内核，状态是连接失败；写成了照常连接', (tester) async {
    initDependencies();
    final bloc = sl<VpnBloc>()..add(const VpnInitRequested());
    late BuildContext context;
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: bloc,
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    expect(bloc.state.failure, VpnErrorKind.kernelFiles, reason: '打开 App 就写着原因');

    bloc.add(const VpnFailureCleared());
    await tester.pump();
    unawaited(requestConnect(context));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(plugin.starts, 0);
    expect(bloc.state.failure, VpnErrorKind.kernelFiles);
    expect(checks, 0, reason: '不会去连，前面的检查也不用做');

    plugin.free = true;
    unawaited(requestConnect(context));
    await tester.pump();
    // 核对配置要读真的文件
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(seconds: 4));
    expect(checks, 1);
    expect(plugin.starts, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('主页启动时不问装不装系统服务：装也装不上', (tester) async {
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    rig.windowsService.emit(
      const WindowsServiceState(status: WindowsServiceStatus.notInstalled, isLoading: false),
    );
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-ok')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}

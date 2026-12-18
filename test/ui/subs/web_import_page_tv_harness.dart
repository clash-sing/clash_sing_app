import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:drift/native.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 电视「用手机添加订阅」页的测试台：底下垫一页，导入页推在上面；导入服务是假的
/// （不起真实的 HTTP 服务），导入的结果由 [succeed] / [fail] 给出。画布 960×540。
class WebImportTvHarness {
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final FakeImportService service = FakeImportService();
  Completer<WebImportResult> _import = Completer<WebImportResult>();

  S l10n(WidgetTester tester) => S.of(tester.element(find.byType(WebImportPageTv, skipOffstage: false)));

  /// 手机提交了一个链接
  Future<void> submit(WidgetTester tester) async {
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
  }

  /// 导入成功（跳过了 [skipped] 个节点），走到成功态出现的那一帧
  Future<void> succeed(WidgetTester tester, {int skipped = 0}) async {
    _import.complete((profile: null, skipped: skipped));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n(tester).webImportSuccess), findsOneWidget);
  }

  /// 导入失败，走到失败态出现（页面先等 300 毫秒再关服务）
  Future<void> fail(WidgetTester tester, Object error) async {
    _import.completeError(error);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text(l10n(tester).webImportFailed), findsOneWidget);
  }
}

/// 底下垫着的那一页
const openerKey = ValueKey('opener');

Future<WebImportTvHarness> pumpWebImportTv(WidgetTester tester, {double textScale = 1, Locale? locale}) async {
  SettingsStorage.mockInit();
  CsSettingsStorage.mockInit();
  CoreStorage.mockInit();
  tester.view.physicalSize = const Size(960, 540);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  late final AppDatabase db;
  await tester.runAsync(() async {
    final tmpDir = await Directory.systemTemp.createTemp('web_import_page_tv_harness');
    mockPathProviderChannel(tmpDir.path);
    db = AppDatabase(NativeDatabase.memory());
    final profiles = ProfileRepository(db: db);
    await profiles.ready;
    sl.registerSingleton<ProfileRepository>(profiles);
    final rules = AppendRuleRepository(db: db);
    await rules.ready;
    sl.registerSingleton<AppendRuleRepository>(rules);
  });
  addTearDown(() async {
    sl.reset();
    await db.close();
  });
  final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
  addTearDown(vpnBloc.close);
  final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
  addTearDown(profileCubit.close);
  final subsCubit = _FakeSubsCubit();
  addTearDown(subsCubit.close);
  sl.registerSingleton<SubsCubit>(subsCubit);
  sl.registerSingleton<ProfileCubit>(profileCubit);

  final harness = WebImportTvHarness();
  await tester.pumpWidget(
    BlocProvider<VpnBloc>.value(
      value: vpnBloc,
      child: MaterialApp(
        navigatorKey: harness.navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: locale,
        home: const Scaffold(body: Text('opener', key: openerKey)),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
      ),
    ),
  );
  unawaited(harness.navigatorKey.currentState!.push(MaterialPageRoute<void>(
    builder: (_) => WebImportPageTv(
      service: harness.service,
      importProfile: (link, name) {
        harness._import = Completer<WebImportResult>();
        return harness._import.future;
      },
    ),
  )));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return harness;
}

class FakeImportService implements WebImportService {
  void Function(Uri link, String? name)? submit;
  bool _running = false;

  @override
  bool get isRunning => _running;

  @override
  Future<Uri?> start({
    required void Function(Uri link, String? name) onSubmit,
    Duration timeout = const Duration(minutes: 5),
  }) async {
    submit = onSubmit;
    _running = true;
    return Uri.parse('http://192.0.2.1:38457');
  }

  @override
  int get generation => 1;

  @override
  bool get noLanAddress => false;

  @override
  Future<void> stop() async => _running = false;

  @override
  Future<void> stopIfCurrent(int generation) => stop();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSubsCubit extends SubsCubit {
  @override
  SubsState get state => const SubsState();

  @override
  void reload() {}
}

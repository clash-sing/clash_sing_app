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
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import 'package:drift/native.dart';

/// 电视「用手机添加订阅」页的界面：各个状态的样子、倒计时、成功页的「完成」、
/// 离开以后导入成功的提示条。导入服务用假的（不起真实的 HTTP 服务），状态机照旧走页面自己的。
void main() {
  late _FakeImportService service;
  final navigatorKey = GlobalKey<NavigatorState>();

  setUp(() {
    service = _FakeImportService();
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });

  final openedDbs = <AppDatabase>[];
  tearDown(() async {
    sl.reset();
    for (final db in openedDbs) {
      await db.close();
    }
    openedDbs.clear();
  });

  /// 内存库和仓库：页面经 get_it 取的几个 Cubit 构造时要读它
  Future<void> bootstrapDb(WidgetTester tester) async {
    await tester.runAsync(() async {
      final tmpDir = await Directory.systemTemp.createTemp('web_import_page_tv_layout_test');
      mockPathProviderChannel(tmpDir.path);
      final db = AppDatabase(NativeDatabase.memory());
      final profiles = ProfileRepository(db: db);
      await profiles.ready;
      sl.registerSingleton<ProfileRepository>(profiles);
      final rules = AppendRuleRepository(db: db);
      await rules.ready;
      sl.registerSingleton<AppendRuleRepository>(rules);
      openedDbs.add(db);
    });
  }

  /// 底下垫一页，再把导入页推上去（成功后要回到这一页）
  Future<void> pumpPage(
    WidgetTester tester, {
    Future<WebImportResult> Function(Uri link, String? name)? importProfile,
    Locale? locale,
    bool middle = false,
  }) async {
    await bootstrapDb(tester);
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    addTearDown(profileCubit.close);
    final subsCubit = _FakeSubsCubit();
    addTearDown(subsCubit.close);
    sl.registerSingleton<SubsCubit>(subsCubit);
    sl.registerSingleton<ProfileCubit>(profileCubit);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpnBloc,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: locale,
          home: const Scaffold(body: Text('opener', key: ValueKey('opener'))),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    if (middle) {
      // 再垫一页（订阅页的位置）：返回多退了一页时能看出来
      unawaited(navigatorKey.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('middle', key: ValueKey('middle'))),
      )));
      await tester.pumpAndSettle();
    }
    unawaited(navigatorKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => WebImportPageTv(service: service, importProfile: importProfile ?? (link, name) => Completer<WebImportResult>().future),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  S l10nOf(WidgetTester tester) => S.of(tester.element(find.byType(WebImportPageTv)));

  testWidgets('服务启动中：写「正在准备…」，不转圈', (tester) async {
    service.pendingStart = Completer<Uri?>();
    await pumpPage(tester);
    expect(find.text(l10nOf(tester).tvImportPreparing), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    service.pendingStart!.complete(null);
    await tester.pump();
  });

  testWidgets('等待手机提交：左边三步和地址（普通文字），右边大二维码；不转圈', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    for (final step in [l10n.tvImportStep1, l10n.tvImportStep2, l10n.tvImportStep3, l10n.tvImportManual]) {
      expect(find.text(step), findsOneWidget, reason: step);
    }
    final url = find.byKey(const ValueKey('tv-import-url'));
    expect(tester.widget<Text>(url).data, _url.toString());
    expect(find.byType(SelectableText), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final qr = tester.getRect(find.byType(QrCodeView));
    expect(qr.left, greaterThan(tester.getRect(find.text(l10n.tvImportStep2)).right));
    expect(qr.left, greaterThan(tester.getRect(url).right));
    // 960×540 的画布上：二维码比原来居中排时（约 204）大得多
    expect(qr.width, greaterThanOrEqualTo(300));
    expect(qr.bottom, lessThanOrEqualTo(540));
  });

  testWidgets('等待手机提交：倒计时每秒改一次，从 5:00 开始', (tester) async {
    await pumpPage(tester);
    final l10n = l10nOf(tester);
    final first = find.textContaining(RegExp(r'(?<!\d)\d:\d\d(?!\d)'));
    expect(first, findsOneWidget);
    final before = tester.widget<Text>(first).data!;
    expect(before == l10n.tvImportWaitingFor('5:00') || before == l10n.tvImportWaitingFor('4:59'), isTrue, reason: before);
    await tester.pump(const Duration(seconds: 1));
    final after = tester.widget<Text>(find.textContaining(RegExp(r'(?<!\d)\d:\d\d(?!\d)'))).data!;
    expect(after, isNot(before));
    await tester.pump(const Duration(seconds: 60));
    expect(find.text(l10n.tvImportWaitingFor('3:59')), findsOneWidget);
  });

  testWidgets('导入中：静止图标和说明，不转圈', (tester) async {
    await pumpPage(tester);
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
    final l10n = l10nOf(tester);
    expect(find.text(l10n.webImportImporting), findsOneWidget);
    expect(find.text(l10n.tvImportImportingNote), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('成功页：「完成」拿着焦点，按确认键马上回到上一页；写着几秒后自动回去', (tester) async {
    final done = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => done.future);
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
    done.complete((profile: null, skipped: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final l10n = l10nOf(tester);
    expect(find.text(l10n.webImportSuccess), findsOneWidget);
    expect(find.text(l10n.tvImportAutoBack(4)), findsOneWidget);
    final chip = find.ancestor(of: find.text(l10n.tvImportDone), matching: find.byType(TvSurface));
    expect(Focus.of(tester.element(chip)).hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byType(WebImportPageTv), findsNothing);
    expect(find.byKey(const ValueKey('opener')), findsOneWidget);
    // 自己回去的计时已经取消：不会再退一页
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const ValueKey('opener')), findsOneWidget);
  });

  testWidgets('成功页上按返回键，退出的过程中到了自动回去的时间：只退一页', (tester) async {
    final done = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => done.future, middle: true);
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
    done.complete((profile: null, skipped: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // 自动回去的计时还差 100 毫秒时按返回键；退出动画还没放完计时就到了
    await tester.pump(const Duration(milliseconds: 3900));
    expect(find.byType(WebImportPageTv), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.byType(WebImportPageTv), findsNothing);
    expect(find.byKey(const ValueKey('middle')), findsOneWidget, reason: '多退了一页');
  });

  testWidgets('导入中按返回离开，后来导入成功：弹提示条「订阅已导入」', (tester) async {
    final done = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => done.future);
    final l10n = l10nOf(tester);
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(WebImportPageTv), findsNothing);

    done.complete((profile: null, skipped: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(l10n.tvImportImportedToast), findsOneWidget);
  });

  testWidgets('在页面上看着导入成功：不弹提示条（页面上已经写了）', (tester) async {
    final done = Completer<WebImportResult>();
    await pumpPage(tester, importProfile: (link, name) => done.future);
    final l10n = l10nOf(tester);
    service.submit!(Uri.parse('https://example.com/sub'), null);
    await tester.pump();
    done.complete((profile: null, skipped: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(l10n.tvImportImportedToast), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('页标题是「用手机添加订阅」', (tester) async {
    await pumpPage(tester, locale: const Locale('zh'));
    expect(find.text('用手机添加订阅'), findsOneWidget);
  });
}

final _url = Uri.parse('http://192.168.1.23:38457');

class _FakeImportService implements WebImportService {
  void Function(Uri link, String? name)? submit;
  Completer<Uri?>? pendingStart;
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
    if (pendingStart != null) return pendingStart!.future;
    return _url;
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

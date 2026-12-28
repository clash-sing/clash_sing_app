import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart' show kDesktopTextScale;
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/subs/desktop/subscription_table.dart';
import 'package:clash_sing_app/src/ui/subs/subs_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart' show AsleepLogo, EmptyMark, PageTitle;
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/recording_vpn_bloc.dart';
import 'subs_page_tv_harness.dart' show FakeItemCubit, FakeSubsCubit;
import '../../helpers/menu_semantics.dart';
import '../widgets/subscription_row_harness.dart' show kRowConfigJson;

const _gb = 1024 * 1024 * 1024;

/// 记下更新了哪几个订阅，不去下载。
class _Items extends FakeItemCubit {
  final synced = <int>[];

  @override
  Future<bool> sync(int profileId, {bool silent = false, bool rerunIfInFlight = false, bool toast = true}) async {
    synced.add(profileId);
    return true;
  }
}

/// 记下换到了哪几个订阅、有没有更新全部。
class _Subs extends FakeSubsCubit {
  _Subs(super.ids);

  final selected = <int>[];
  int syncedAll = 0;

  @override
  void select(int profileId) => selected.add(profileId);

  @override
  Future<List<bool>> syncAll({bool toast = true}) async {
    syncedAll++;
    return const [];
  }
}

/// 鼠标操作的平台上的订阅页：一张表，名称、剩余流量、到期、上次更新各一列。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  final now = DateTime.now();

  // SubsCubit 建的时候读一次订阅库：给一个空的，整个文件共用
  late AppDatabase db;
  late ProfileRepository repository;
  setUpAll(() async {
    // 拉丁字母和数字按真的字体量宽度
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    db = AppDatabase(NativeDatabase.memory());
    repository = ProfileRepository(db: db);
    await repository.ready;
  });
  tearDownAll(() => db.close());

  late _Items items;
  late _Subs subs;
  late RecordingVpnBloc vpn;
  final opened = <String>[];

  ProfileEntry profile(
    int id,
    String name, {
    int? used,
    int? total,
    DateTime? expire,
    DateTime? updated,
    String? webPageUrl,
  }) => ProfileEntry(
    id: id,
    userOrder: id,
    name: name,
    url: 'https://example.com/sub/$id',
    webPageUrl: webPageUrl,
    outboundsCount: 33,
    uploadBytes: 0,
    downloadBytes: used,
    totalBytes: total,
    expireAt: expire == null ? null : expire.millisecondsSinceEpoch ~/ 1000,
    lastUpdated: updated ?? DateTime(now.year, now.month, now.day, 0, 5),
  );

  // 正常的订阅：配置文件读出来了（没有 singBox 的条目是「配置文件读不到」那一种）
  SubscriptionItemEntry entry(ProfileEntry p) => SubscriptionItemEntry(
    profile: p,
    singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
    syncStatus: SyncStatus.success,
  );

  /// 三个订阅：流量够的、快用完的、没有提供流量和到期的。
  List<SubscriptionItemEntry> three() => [
    entry(profile(1, '示例订阅', used: 37 * _gb, total: 200 * _gb, expire: DateTime(now.year, now.month, now.day + 48))),
    entry(profile(2, '备用订阅', used: 92 * _gb, total: 100 * _gb, expire: DateTime(now.year, now.month, now.day + 2))),
    entry(profile(3, 'node-a', updated: DateTime(now.year - 1, 3, 4, 9, 12))),
  ];

  Future<void> open(
    WidgetTester tester, {
    List<SubscriptionItemEntry>? entries,
    Size size = const Size(640, 660),
    Locale locale = const Locale('zh'),
    double textScale = 1,
    bool connected = false,
  }) async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    opened.clear();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    vpn = RecordingVpnBloc();
    addTearDown(vpn.close);
    if (connected) vpn.push(const VpnState(proxyState: ProxyStarted()));
    final profiles = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profiles.close);
    final all = entries ?? three();
    items = _Items();
    addTearDown(items.close);
    for (final e in all) {
      items.put(e);
    }
    sl.registerSingleton<ProfileRepository>(repository);
    subs = _Subs([for (final e in all) e.profile!.id]);
    addTearDown(subs.close);
    addTearDown(sl.reset);
    final router = GoRouter(
      initialLocation: AppRouter.subs,
      routes: [
        GoRoute(
          path: AppRouter.subs,
          builder: (_, _) => const DesktopShellScope(child: SubsPage()),
        ),
        GoRoute(
          path: AppRouter.editSub,
          builder: (_, state) {
            opened.add(state.pathParameters['id']!);
            return const Scaffold(body: Text('编辑页'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profiles),
          BlocProvider<SubscriptionItemCubit>.value(value: items),
          BlocProvider<SubsCubit>.value(value: subs),
        ],
        child: MaterialApp.router(
          theme: appTheme(Brightness.light, connected: connected),
          locale: locale,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  S l10n(WidgetTester tester) => S.of(tester.element(find.byType(SubsPage)));
  Finder row(int id) => find.byKey(ValueKey('subscription-row-$id'));
  Finder inRow(int id, Finder what) => find.descendant(of: row(id), matching: what);
  Finder keyed(String key) => find.byKey(ValueKey(key));
  const actions = ['subscription_sync', 'subscription_edit', 'subscription_more'];

  Future<TestGesture> hover(WidgetTester tester, Finder at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(at));
    await tester.pumpAndSettle();
    return mouse;
  }

  Future<void> rightClick(WidgetTester tester, Finder at) async {
    final gesture = await tester.startGesture(
      tester.getCenter(at),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    // 鼠标移开：行还亮着只能是因为菜单开着
    await gesture.removePointer();
    await tester.pumpAndSettle();
  }

  void expectNothingCut(WidgetTester tester, {String? reason}) {
    for (final e in find.byType(RichText).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      expect(p.didExceedMaxLines, isFalse, reason: '${reason ?? ''}「${p.text.toPlainText()}」没有写全');
    }
  }

  testWidgets('一张表：四列有表头，几个订阅的流量、到期、上次更新上下对齐', (tester) async {
    await open(tester);
    final s = l10n(tester);
    for (final (header, cell) in [
      (s.columnName, '示例订阅'),
      (s.columnTrafficLeft, '163 GB / 200 GB'),
      (s.columnExpiry, '48 天'),
      (s.columnUpdated, '今天 00:05'),
    ]) {
      final left = tester.getRect(find.text(header)).left;
      expect(
        tester.getRect(inRow(1, find.text(cell, findRichText: true)).first).left,
        closeTo(left, 0.5),
        reason: header,
      );
    }
    expect(
      tester.getRect(inRow(2, find.text('8 GB / 100 GB', findRichText: true)).first).left,
      closeTo(tester.getRect(inRow(1, find.text('163 GB / 200 GB', findRichText: true)).first).left, 0.5),
    );
    expect(tester.takeException(), isNull);
  }, variant: desktop);

  testWidgets('订阅放不下，macOS：下沿渐隐，看得出下面还有；Windows 不渐隐', (tester) async {
    await open(tester);
    final list = find.byKey(const PageStorageKey('subs-list'));
    final faded = find.ancestor(of: list, matching: find.byType(ShaderMask));
    expect(faded, findsNothing, reason: '放得下');
    tester.view.physicalSize = Size(tester.view.physicalSize.width, 190);
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first).position.maxScrollExtent, greaterThan(2));
    expect(faded, defaultTargetPlatform == TargetPlatform.macOS ? findsOneWidget : findsNothing);
  }, variant: desktop);

  testWidgets('数字不比订阅名大；快用完、快到期的标红，其余不标', (tester) async {
    await open(tester);
    final tone = AppTone.of(tester.element(row(1)));
    TextStyle styleOf(Finder text) => tester.renderObject<RenderParagraph>(text).text.style!;
    final name = styleOf(inRow(1, find.descendant(of: find.text('示例订阅'), matching: find.byType(RichText))));
    Finder number(int id, String text) =>
        inRow(id, find.descendant(of: find.text(text), matching: find.byType(RichText)));
    for (final (id, text, color) in [(1, '48 天', tone.ink), (2, '2 天', tone.bad)]) {
      expect(styleOf(number(id, text)).fontSize, lessThanOrEqualTo(name.fontSize!));
      expect(styleOf(number(id, text)).color, color);
    }
    Color? traffic(int id, String text) {
      final p = tester.renderObject<RenderParagraph>(inRow(id, find.text(text, findRichText: true)).first);
      Color? color;
      p.text.visitChildren((span) {
        if (span is TextSpan && (span.text?.startsWith(RegExp('[0-9]')) ?? false)) {
          color = span.style?.color;
          return false;
        }
        return true;
      });
      return color;
    }

    expect(traffic(1, '163 GB / 200 GB'), tone.ink);
    expect(traffic(2, '8 GB / 100 GB'), tone.bad);
  }, variant: desktop);

  testWidgets('剩余的那一条按剩下的比例画', (tester) async {
    await open(tester);
    double share(int id) =>
        tester.getSize(inRow(id, keyed('traffic-left'))).width / tester.getSize(inRow(id, keyed('traffic-bar'))).width;
    expect(share(1), closeTo(163 / 200, 0.01));
    expect(share(2), closeTo(0.08, 0.01));
    expect(inRow(3, keyed('traffic-bar')), findsNothing);
  }, variant: desktop);

  testWidgets('剩余的那一条不用品牌蓝：蓝只说「连着」，没在用的订阅也有这一条', (tester) async {
    await open(tester, connected: true);
    Color? bar(int id) {
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: inRow(id, keyed('traffic-left')), matching: find.byType(DecoratedBox)),
      );
      return (box.decoration as ShapeDecoration).color;
    }

    final tone = AppTone.resolve(Brightness.light, connected: true);
    expect(bar(1), tone.sel);
    expect(bar(2), tone.bad);
  }, variant: desktop);

  testWidgets('没有提供流量和到期的写「—」；不限量、长期、用完、到期各有各的写法', (tester) async {
    await open(
      tester,
      entries: [
        entry(profile(1, 'a')),
        entry(profile(2, 'b', used: 5 * _gb)),
        entry(profile(3, 'c', used: 60 * _gb, total: 50 * _gb, expire: DateTime(now.year, now.month, now.day - 3))),
        entry(profile(4, 'd', used: 1, total: 50 * _gb, expire: now)),
      ],
    );
    expect(inRow(1, find.text('—')), findsNWidgets(2));
    expect(inRow(2, find.text('不限')), findsOneWidget);
    expect(inRow(2, find.text('长期')), findsOneWidget);
    expect(inRow(3, find.text('0 GB / 50 GB', findRichText: true)), findsWidgets);
    expect(inRow(3, find.text('已到期')), findsOneWidget);
    expect(inRow(4, find.text('今天')), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: desktop);

  testWidgets('上次更新不是今年的写到年', (tester) async {
    await open(tester);
    expect(inRow(3, find.text('${now.year - 1}-03-04')), findsOneWidget);
  }, variant: desktop);

  testWidgets('更新、编辑、更多只在鼠标停着的那一行出现，出现前后别的东西不动', (tester) async {
    await open(tester);
    for (final key in actions) {
      expect(keyed(key), findsNothing);
    }
    final before = tester.getRect(inRow(2, find.text('2 天')));
    final height = tester.getSize(row(2)).height;
    final mouse = await hover(tester, find.text('备用订阅'));
    for (final key in actions) {
      expect(inRow(2, keyed(key)), findsOneWidget, reason: key);
      expect(inRow(1, keyed(key)), findsNothing, reason: key);
    }
    expect(tester.getRect(inRow(2, find.text('2 天'))), before);
    expect(tester.getSize(row(2)).height, height);
    await mouse.moveTo(const Offset(300, 640));
    await tester.pumpAndSettle();
    expect(keyed('subscription_sync'), findsNothing);
  }, variant: desktop);

  testWidgets('行尾的更新、编辑对的是这一行，不会顺带换订阅', (tester) async {
    await open(tester);
    await hover(tester, find.text('备用订阅'));
    await tester.tap(inRow(2, keyed('subscription_sync')));
    await tester.pumpAndSettle();
    expect(items.synced, [2]);
    await tester.tap(inRow(2, keyed('subscription_edit')));
    await tester.pumpAndSettle();
    expect(opened, ['2']);
    expect(subs.selected, isEmpty);
  }, variant: desktop);

  testWidgets('点一行就换成当前订阅；点的就是当前的不换', (tester) async {
    await open(tester);
    await tester.tap(find.text('示例订阅'));
    await tester.pumpAndSettle();
    expect(subs.selected, isEmpty);
    await tester.tap(find.text('备用订阅'));
    await tester.pumpAndSettle();
    expect(subs.selected, [2]);
  }, variant: desktop);

  testWidgets('已连接时换订阅先问一句，写上订阅名', (tester) async {
    await open(tester, connected: true);
    await tester.tap(find.text('备用订阅'));
    await tester.pumpAndSettle();
    expect(subs.selected, isEmpty);
    expect(find.text(l10n(tester).switchSubscriptionTitle('备用订阅')), findsOneWidget);
    await tester.tap(find.text(l10n(tester).switchAction));
    await tester.pumpAndSettle();
    expect(subs.selected, [2]);
  }, variant: desktop);

  testWidgets('右键菜单：删除单独一段、用红字；菜单开着时看得出是哪一行', (tester) async {
    await open(tester);
    await rightClick(tester, find.text('备用订阅'));
    final s = l10n(tester);
    final delete = find.text(s.deleteSubscription);
    expect(delete, findsOneWidget);
    expect(tester.widget<Text>(delete).style!.color, AppTone.of(tester.element(row(1))).bad);
    final line = tester.getRect(find.byType(PopupMenuDivider));
    expect(line.bottom, lessThanOrEqualTo(tester.getRect(delete).top));
    expect(line.top, greaterThan(tester.getRect(find.text(s.editSubscription)).bottom));
    // 菜单开着：这一行的三颗键还在
    expect(inRow(2, keyed('subscription_more')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(keyed('subscription_more'), findsNothing);
    expect(subs.selected, isEmpty);
  }, variant: desktop);

  testWidgets('正在更新：行尾是进度指示，不等鼠标移上去', (tester) async {
    await open(tester);
    items.put(items.state.items[2]!.copyWith(syncStatus: SyncStatus.loading));
    await tester.pump();
    await tester.pump();
    final spinner = inRow(2, find.byType(CircularProgressIndicator));
    expect(spinner, findsOneWidget);
    expect(tester.getRect(spinner).left, greaterThan(tester.getRect(inRow(2, find.text('今天 00:05'))).right));
  }, variant: desktop);

  testWidgets('更新失败写在这一行下面，带「重试」', (tester) async {
    await open(tester);
    items.put(items.state.items[2]!.copyWith(syncStatus: SyncStatus.error, failure: SyncFailure.timeout));
    await tester.pumpAndSettle();
    final reason = inRow(2, find.text('更新失败：超时'));
    expect(reason, findsOneWidget);
    expect(tester.getRect(reason).top, greaterThan(tester.getRect(find.text('备用订阅')).bottom));
    // 图标和订阅名在同一条竖线上
    final icon = tester.getRect(inRow(2, find.byType(Icon)).first);
    expect(icon.left, closeTo(tester.getRect(find.text('备用订阅')).left, 1));
    await tester.tap(inRow(2, keyed('subscription_failure_action')));
    await tester.pumpAndSettle();
    expect(items.synced, [2]);
  }, variant: desktop);

  group('订阅名前面的字标', () {
    Finder mark(int id) => inRow(id, find.byType(SubscriptionMark));
    Color fill(WidgetTester tester, int id) =>
        ((tester.widget<Container>(find.descendant(of: mark(id), matching: find.byType(Container))).decoration!)
                as BoxDecoration)
            .color!;

    testWidgets('每个订阅一个：名字里的第一个字，排在名字前面，不挤到名字', (tester) async {
      await open(tester);
      for (final (id, letter, name) in [(1, '示', '示例订阅'), (2, '备', '备用订阅'), (3, 'N', 'node-a')]) {
        expect(find.descendant(of: mark(id), matching: find.text(letter)), findsOneWidget, reason: name);
        final (m, n) = (tester.getRect(mark(id)), tester.getRect(find.text(name)));
        expect(m.size, const Size(32, 32));
        expect(n.left - m.right, 12, reason: name);
        expect(tester.getSize(row(id)).height, 59, reason: '行高不变');
      }
      expectNothingCut(tester);
    }, variant: desktop);

    for (final connected in [false, true]) {
      testWidgets('相邻的几个订阅颜色不同；颜色跟着订阅走，和排第几、连没连上无关（$connected）', (tester) async {
        await open(tester, entries: connected ? three().reversed.toList() : three(), connected: connected);
        final colors = [for (final id in [1, 2, 3]) fill(tester, id)];
        expect(colors.toSet().length, 3);
        expect(colors, [for (final id in [1, 2, 3]) SubscriptionMark.colorOf(id)]);
      }, variant: desktop);
    }

    // 桌面的字比系统字号大一档（kDesktopTextScale）。Windows 的窗口宽里有 16 是系统的边框，
    // 第一次打开时 856 宽的窗口画面宽 840，订阅页宽 608；macOS 没有边框，宽 624
    testWidgets('第一次打开的窗口里就看得到；窗口再拉宽，字标一直在，名字也一直排得开', (tester) async {
      for (final width in [608.0, 624.0, 650.0, 680.0, 720.0, 800.0, 1000.0]) {
        await open(tester, size: Size(width, 640), textScale: kDesktopTextScale);
        expect(find.byType(SubscriptionMark), findsNWidgets(3), reason: '$width');
        final name = tester.getRect(mark(1)).right + 12;
        final next = tester.getRect(find.text(l10n(tester).columnTrafficLeft)).left;
        expect(next - 12 - name, greaterThanOrEqualTo(120), reason: '$width：留给名字的宽');
        expectNothingCut(tester, reason: '$width：');
        await tester.pumpWidget(const SizedBox());
        await sl.reset();
      }
    }, variant: desktop);

    testWidgets('名字以符号或国旗开头：取后面第一个字；一个字都没有时画书签', (tester) async {
      await open(
        tester,
        entries: [entry(profile(1, '【🇯🇵 机场】')), entry(profile(2, '🚀 fast')), entry(profile(3, '★★★'))],
      );
      expect(find.descendant(of: mark(1), matching: find.text('机')), findsOneWidget);
      expect(find.descendant(of: mark(2), matching: find.text('F')), findsOneWidget);
      expect(find.descendant(of: mark(3), matching: find.byIcon(CsIcons.bookmark)), findsOneWidget);
    }, variant: desktop);

    testWidgets('字标是装饰：读屏不读；系统字号调大时它不变大', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, size: const Size(1100, 780), textScale: 1.5);
      expect(tester.getSize(mark(1)), const Size(32, 32));
      expect(find.bySemanticsLabel('示'), findsNothing);
      handle.dispose();
    }, variant: desktop);

    for (final width in [400.0, 470.0]) {
      testWidgets('窗口再窄、名字本来就排不开时不画（宽 $width）', (tester) async {
        await open(tester, size: Size(width, 800));
        expect(find.byType(SubscriptionMark), findsNothing);
      }, variant: desktop);
    }

    test('白字在每一种底上不低于 4.5:1；色块和行的底分得开（选中的行也是）；都不是品牌蓝（蓝只说连着）', () {
      double contrast(Color a, Color b) {
        final (la, lb) = (a.computeLuminance(), b.computeLuminance());
        return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
      }

      final colors = {for (var id = 1; id <= 12; id++) SubscriptionMark.colorOf(id)};
      expect(colors.length, 4);
      for (final c in colors) {
        expect(contrast(c, const Color(0xFFFFFFFF)), greaterThanOrEqualTo(4.5), reason: '$c');
        final (hsl, brand) = (HSLColor.fromColor(c), HSLColor.fromColor(AppTone.brand));
        expect((hsl.hue - brand.hue).abs() > 25 || hsl.saturation < 0.35, isTrue, reason: '$c');
        for (final brightness in Brightness.values) {
          for (final connected in [false, true]) {
            final tone = AppTone.resolve(brightness, connected: connected, desktop: true);
            final sheet = DesktopLook.sheet(tone, brightness);
            for (final ground in [sheet, Color.alphaBlend(DesktopLook.selectedFill(tone), sheet)]) {
              expect(contrast(c, ground), greaterThanOrEqualTo(2.4), reason: '$c ${brightness.name} $connected');
            }
          }
        }
      }
    });
  });

  testWidgets('标题栏是两颗带字的按钮：更新全部、添加订阅', (tester) async {
    await open(tester);
    final s = l10n(tester);
    // 两颗平时都有底色：浅色和深色一样，不是鼠标移上去才画
    for (final label in [s.updateAll, s.addSubscription]) {
      final pill = tester
          .widgetList<Container>(find.ancestor(of: find.text(label), matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<ShapeDecoration>()
          .first;
      expect(pill.color!.a, 1, reason: label);
    }
    await tester.tap(find.text(s.updateAll));
    await tester.pumpAndSettle();
    expect(subs.syncedAll, 1);
    await tester.tap(find.text(s.addSubscription));
    await tester.pumpAndSettle();
    expect(opened, [':id']);
  }, variant: desktop);

  testWidgets('一个订阅都没有：没有表头和「更新全部」，只有「还没有订阅」和一颗按钮', (tester) async {
    await open(tester, entries: const []);
    final s = l10n(tester);
    expect(find.text(s.noSubscriptionsYet), findsOneWidget);
    expect(find.text(s.columnName), findsNothing);
    expect(find.text(s.updateAll), findsNothing);
    expect(keyed('subs-add-subscription'), findsOneWidget);
    expect(find.text(s.addSubscription), findsOneWidget);
  }, variant: desktop);

  testWidgets('一个订阅都没有：「添加订阅」和主页那颗一样大，下面一行写快捷键', (tester) async {
    await open(tester, entries: const []);
    final add = keyed('subs-add-subscription');
    // 主页那颗，外面一圈 4 留给焦点框；最窄 148
    expect(tester.getSize(add).height, PointerDensity.primary + 8);
    expect(tester.getSize(add).width, greaterThanOrEqualTo(148 + 8));
    expect(tester.widget<Text>(find.descendant(of: add, matching: find.byType(Text))).style?.fontSize, 14);
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final hint = find.textContaining(mac ? '⌘' : 'Ctrl');
    expect(hint, findsOneWidget);
    expect(tester.getRect(hint).top, greaterThan(tester.getRect(add).bottom));
  }, variant: desktop);

  testWidgets('一个订阅都没有：和主页是同一块——睡着的猫、同样大小的标题', (tester) async {
    await open(tester, entries: const []);
    expect(find.byType(AsleepLogo), findsOneWidget);
    expect(find.byType(EmptyMark), findsNothing);
    final style = tester.widget<Text>(find.text(l10n(tester).noSubscriptionsYet)).style!;
    expect((style.fontSize, style.fontWeight), (20, FontWeight.w800));
  }, variant: desktop);

  testWidgets('订阅名：当前的粗体，别的常规字重', (tester) async {
    await open(tester);
    TextStyle? styleOf(String text) => tester.renderObject<RenderParagraph>(find.text(text).first).text.style;
    expect(styleOf('示例订阅')?.fontWeight, FontWeight.w800);
    expect(styleOf('备用订阅')?.fontWeight, FontWeight.w400);
  }, variant: desktop);

  testWidgets('标题和表头之间的间距和规则页的层间距一样（DesktopLook.layerGap）', (tester) async {
    await open(tester, size: const Size(1100, 780));
    final gap = tester.getRect(find.byType(SubscriptionTableHeader)).top - tester.getRect(find.byType(PageTitle)).bottom;
    expect(gap, DesktopLook.layerGap);
    expect(gap, greaterThanOrEqualTo(12));
  }, variant: desktop);

  testWidgets('最大化：表格铺满窗口，左右各留 14；多出来的宽几列按比例分，名称分得最多；标题栏的按钮和表的右边对齐', (tester) async {
    await open(tester, size: const Size(1000, 780));
    double left(String header) => tester.getRect(find.text(header)).left;
    List<double> widths(double window) => [
      left('剩余流量') - left('名称'),
      left('到期') - left('剩余流量'),
      left('上次更新') - left('到期'),
      window - left('上次更新'),
    ];
    final before = widths(1000);
    for (final width in [1320.0, 1536.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 780);
      await tester.pumpAndSettle();
      final table = tester.getRect(row(1));
      expect((table.left, table.right), (14.0, width - 14), reason: '$width');
      final add = tester.getRect(keyed('subs-add'));
      expect(add.right, closeTo(table.right, 1), reason: '$width');
    }
    final grown = [for (final (i, w) in widths(1920).indexed) w - before[i]];
    expect(grown, everyElement(greaterThan(0)));
    expect(grown.first, greaterThan(920 / 2));
  }, variant: desktop);

  for (final locale in const [Locale('zh'), Locale('en')]) {
    for (final scale in const [1.0, 1.5]) {
      testWidgets('最窄的窗口、默认窗口（$locale，字号 $scale 倍）：不溢出，流量和到期写得全', (tester) async {
        for (final width in [minimumWindowSize.width - DesktopSidebar.railWidth, 640.0]) {
          await open(tester, size: Size(width, 560), locale: locale, textScale: scale);
          expect(tester.takeException(), isNull, reason: '宽 $width');
          expectNothingCut(tester, reason: '宽 $width：');
          await tester.pumpWidget(const SizedBox());
          await sl.reset();
        }
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }
  }

  testWidgets('最窄的窗口：没有「上次更新」这一列，写在名字下面', (tester) async {
    await open(tester, size: Size(minimumWindowSize.width - DesktopSidebar.railWidth, 560));
    final s = l10n(tester);
    expect(find.text(s.columnUpdated), findsNothing);
    expect(inRow(1, find.text(s.nodeTotalAndUpdated('33', '今天 00:05'))), findsOneWidget);
  }, variant: desktop);

  testWidgets('读屏：一行读成一句话；键盘一行停一次', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel(RegExp('^备用订阅.*8 GB.*100 GB')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^163 GB')), findsNothing);
    handle.dispose();
  }, variant: desktop);

  testWidgets('读屏：右键菜单的几项挂在每一行自己身上', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    for (final id in [1, 2]) {
      expectMenuActionOnRow(tester, row(id), l10n(tester).editSubscription);
    }
    handle.dispose();
  }, variant: desktop);

  group('用键盘从菜单里删掉一个订阅', () {
    bool onRow(int id) {
      final focus = FocusManager.instance.primaryFocus?.context;
      return focus != null && find.descendant(of: row(id), matching: find.byWidget(focus.widget)).evaluate().contains(focus);
    }

    Future<void> walkTo(WidgetTester tester, int id) async {
      for (var i = 0; i < 12 && !onRow(id); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(onRow(id), isTrue, reason: '测试的前提');
    }

    Future<void> confirmDelete(WidgetTester tester) async {
      final s = l10n(tester);
      await tester.tap(find.text(s.deleteSubscription));
      await tester.pumpAndSettle();
      expect(find.text(s.confirmDelete), findsNothing, reason: '标题写着删哪一个');
      await tester.tap(find.text(s.delete).last);
      await tester.pumpAndSettle();
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
    }

    for (final delay in [Duration.zero, const Duration(milliseconds: 200)]) {
      testWidgets('焦点到同一个位置的那一行；删的是最后一行就到上一行（删除用时 ${delay.inMilliseconds} 毫秒）', (tester) async {
        await open(tester);
        subs.deleteDelay = delay;
        await walkTo(tester, 2);
        await openMenu(tester);
        await confirmDelete(tester);
        await tester.pump(delay);
        await tester.pumpAndSettle();
        expect(row(2), findsNothing);
        expect(onRow(3), isTrue);
        await openMenu(tester);
        await confirmDelete(tester);
        await tester.pump(delay);
        await tester.pumpAndSettle();
        expect(row(3), findsNothing);
        expect(onRow(1), isTrue);
      }, variant: desktop);
    }

    testWidgets('确认框的标题写着删哪一个，下面只说不可撤销', (tester) async {
      await open(tester);
      await rightClick(tester, find.text('备用订阅'));
      await tester.tap(find.text(l10n(tester).deleteSubscription));
      await tester.pumpAndSettle();
      expect(find.text('删除「备用订阅」？'), findsOneWidget);
      expect(find.text('此操作不可撤销。'), findsOneWidget);
    }, variant: desktop);

    testWidgets('用鼠标右键删的不动焦点', (tester) async {
      await open(tester);
      await rightClick(tester, find.text('备用订阅'));
      await confirmDelete(tester);
      expect(row(2), findsNothing);
      expect(onRow(1) || onRow(3), isFalse);
    }, variant: desktop);
  });

  testWidgets('手机上仍是原来那一份', (tester) async {
    await open(tester, size: const Size(400, 800));
    expect(find.text(l10n(tester).columnName), findsNothing);
    expect(row(1), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('尺寸表：表头 33、一行 59；剩余流量的数字和名称、天数在一条线上，进度条不动', (tester) async {
    await open(tester, size: const Size(624, 668), textScale: kDesktopTextScale);
    expect(tester.getSize(find.byType(SubscriptionTableHeader)).height, 33);
    expect(tester.getSize(row(1)).height, 59);
    // 块的左边 14，表格里的字 24；右边的按钮到 14
    expect(tester.getTopLeft(find.text(l10n(tester).subscriptions)).dx, 24);
    expect(tester.getTopLeft(row(1)).dx, 14);
    expect(tester.getTopRight(keyed('subs-add')).dx, 624 - 14);
    // 三处开头的字是同一个字号：上沿对齐就是在一条线上
    double top(Finder text) => tester.getRect(text).top;

    Finder said(String text) => inRow(
      1,
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == text),
    );
    final name = top(said('示例订阅'));
    expect(top(said('163 GB / 200 GB')), moreOrLessEquals(name, epsilon: 1));
    expect(top(said('48 天')), moreOrLessEquals(name, epsilon: 1));
    // 条在一行中线下面 11 到 15
    final bar = tester.getRect(inRow(1, keyed('traffic-bar')));
    expect(bar.top - tester.getCenter(row(1)).dy, moreOrLessEquals(11, epsilon: 0.6));
  }, variant: desktop);
}

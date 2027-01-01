import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _Vpn extends VpnBloc {
  _Vpn() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

/// 一个可以手动选的分组，六个节点。
class _Proxies extends ProxiesCubit {
  _Proxies(VpnBloc vpn, ProfileCubit profile, SubscriptionItemCubit items)
    : super(
        vpnBloc: vpn,
        profileCubit: profile,
        subscriptionItemCubit: items,
        groupCubit: GroupCubit(vpnBloc: vpn, profileCubit: profile, subscriptionItemCubit: items),
      );

  static final _items = [
    for (var i = 0; i < 6; i++)
      ClientGroupItem(tag: 'node-$i', type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0),
  ];

  @override
  ProxiesState get state => ProxiesState(
    groups: [
      ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-0',
        isExpand: false,
        items: _items,
      ),
    ],
    groupItems: _items.toSet(),
  );
}

/// 节点页工具条上「排序」「视图」两颗胶囊的样子：平板上是一段同色同字重的字，
/// 鼠标操作的平台上名称淡、值深而且重。
void main() {
  Future<void> pump(WidgetTester tester) async {
    SettingsStorage.mockInit();
    final vpn = _Vpn();
    addTearDown(vpn.close);
    final profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    final items = SubscriptionItemCubit();
    addTearDown(items.close);
    final proxies = _Proxies(vpn, profile, items);
    addTearDown(proxies.close);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpn),
          BlocProvider<ProfileCubit>.value(value: profile),
          BlocProvider<ProxiesCubit>.value(value: proxies),
        ],
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const DesktopShellScope(child: ProxiesPageMobile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 胶囊里「名称 值」那一段的每一段字和它画出来的样子。
  List<(String, TextStyle)> runs(WidgetTester tester, Finder capsule) {
    final out = <(String, TextStyle)>[];
    void walk(InlineSpan span, TextStyle inherited) {
      final style = inherited.merge(span.style);
      if (span is! TextSpan) return;
      if (span.text case final text? when text.isNotEmpty) out.add((text, style));
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    final label = find.descendant(of: capsule, matching: find.byType(RichText)).first;
    walk(tester.renderObject<RenderParagraph>(label).text, const TextStyle());
    return out;
  }

  /// 箭头图标的右边到胶囊右边。
  double endGap(WidgetTester tester, Finder capsule) =>
      tester.getRect(capsule).right -
      tester.getRect(find.descendant(of: capsule, matching: find.byIcon(CsIcons.expandMore))).right;

  for (final (key, name) in [('proxies-sort-inline', '排序'), ('proxies-view-inline', '视图')]) {
    final capsule = find.byKey(ValueKey(key));

    testWidgets('平板：「$name」是一段同色同字重的字，右边距是 8', (tester) async {
      await pump(tester);
      final tone = AppTone.of(tester.element(capsule));
      final text = runs(tester, capsule);
      expect(text.map((r) => r.$1).join(), startsWith('$name '));
      expect({for (final (_, s) in text) s.color}, {tone.ink}, reason: '平板上胶囊里的字应当是同一个颜色');
      expect({for (final (_, s) in text) s.fontWeight}, hasLength(1), reason: '平板上胶囊里的字应当一样重');
      expect(endGap(tester, capsule), 8, reason: '平板上右边距应当是 8');
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('鼠标操作的平台：「$name」的名称淡、值深而且重，右边距是 5.5', (tester) async {
      await pump(tester);
      final tone = AppTone.of(tester.element(capsule));
      final [(label, dim), (_, strong)] = runs(tester, capsule);
      expect(label.trim(), name);
      expect((dim.color, strong.color), (tone.mut, tone.ink));
      expect(strong.fontWeight!.value, greaterThan(dim.fontWeight!.value));
      expect(endGap(tester, capsule), 5.5);
    }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
  }
}

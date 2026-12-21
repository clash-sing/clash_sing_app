import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show SnackBar;

import 'subscription_row_harness.dart';

/// 订阅页「…」里的「更新订阅」：一次更新只告诉一次结果。
void main() {
  /// 读屏播报了哪几句。
  List<String> captureAnnouncements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
      final map = (message as Map).cast<String, dynamic>();
      if (map['type'] == 'announce') said.add(((map['data'] as Map)['message']) as String);
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    return said;
  }

  final more = find.byKey(const ValueKey('subscription_more'));

  SubscriptionFetchResult ok(String url) => SubscriptionFetchResult(
    singBox: SingBox.fromJson(jsonDecode(kRowConfigJson) as Map<String, dynamic>),
    name: kRowName,
    outboundsCount: 1,
    lastUpdated: 1700000000000,
    subscribeUrl: url,
    webPageUrl: '',
    isLocalFile: false,
    skippedOutbounds: const [],
  );

  /// 让抓取结束（成功或失败），等条目换成结束后的状态。
  Future<void> finish(
    WidgetTester tester,
    ({SubscriptionItemCubit cubit, int id}) row,
    Completer<SubscriptionFetchResult> fetch, {
    required bool success,
  }) async {
    await tester.runAsync(() async {
      if (success) {
        fetch.complete(ok('https://example.com/sub'));
      } else {
        fetch.completeError(TimeoutException('slow'));
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    final want = success ? SyncStatus.success : SyncStatus.error;
    await waitUntil(tester, () => row.cubit.state.entryOf(row.id)?.syncStatus == want);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(more);
    await tester.pumpAndSettle();
  }

  Future<void> pickSync(WidgetTester tester, S l10n) async {
    await tester.tap(find.text(l10n.syncSubscription));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('更新还没结束时从已经打开的面板再选一次「更新订阅」：不再发起，结束后只告诉一次结果', (tester) async {
    final said = captureAnnouncements(tester);
    var calls = 0;
    final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) {
        calls++;
        return fetch.future;
      },
    );
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 面板在更新开始之前打开（例如别处发起了同一个订阅的更新），留到更新开始以后再选
    await openSheet(tester);
    syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);
    await waitUntil(tester, () => calls == 1);
    await pickSync(tester, l10n);
    expect(calls, 1);

    await tester.runAsync(() async {
      fetch.completeError(TimeoutException('slow'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitUntil(tester, () => row.cubit.state.entryOf(row.id)?.syncStatus == SyncStatus.error);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(said, hasLength(1), reason: '一次更新只告诉一次，实际播报了：$said');
  });

  for (final success in [true, false]) {
    final outcome = success ? '成功' : '失败';
    testWidgets('不播报的在途更新（自动更新）还没结束时从已经打开的面板选「更新订阅」：不多抓，$outcome后读屏恰好告诉一次结果', (tester) async {
      final said = captureAnnouncements(tester);
      var calls = 0;
      final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      final row = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) {
          calls++;
          return fetch.future;
        },
      );
      final context = tester.element(find.byType(SubscriptionItem));
      final l10n = S.of(context);

      // 面板在更新开始之前打开；随后自动更新对同一个订阅发起一次不播报的更新
      await openSheet(tester);
      row.cubit.sync(row.id, silent: true);
      await waitUntil(tester, () => calls == 1);
      await pickSync(tester, l10n);
      expect(calls, 1, reason: '加入在途的更新，不多抓一次');

      await finish(tester, row, fetch, success: success);

      expect(said, hasLength(1), reason: '加入不播报的在途更新，结束时读屏恰好告诉一次结果，实际播报了：$said');
      if (success) expect(said.single, l10n.a11ySyncDone);
    });
  }

  testWidgets('不播报的在途更新还没结束时从鼠标平台的「…」菜单选「更新订阅」：不多抓，结束后读屏恰好告诉一次结果', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final said = captureAnnouncements(tester);
      var calls = 0;
      final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
      final row = await pumpSubscriptionRow(
        tester,
        fetcher: (profile) {
          calls++;
          return fetch.future;
        },
      );
      final l10n = S.of(tester.element(subscriptionRowFinder));

      // 「更多」键在更新期间不画，所以菜单在更新开始之前打开
      await hoverSubscriptionRow(tester, find.text(kRowName));
      await tester.tap(more);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      row.cubit.sync(row.id, silent: true);
      await waitUntil(tester, () => calls == 1);
      await pickSync(tester, l10n);
      expect(calls, 1, reason: '加入在途的更新，不多抓一次');

      await finish(tester, row, fetch, success: false);

      expect(said, hasLength(1), reason: '加入不播报的在途更新，结束时读屏恰好告诉一次结果，实际播报了：$said');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('「更新全部」还没结束时从已经打开的面板选「更新订阅」：不多抓，读屏只听到「更新全部」的那一句汇总', (tester) async {
    final said = captureAnnouncements(tester);
    var calls = 0;
    final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) {
        calls++;
        return fetch.future;
      },
    );
    sl.registerSingleton<SubscriptionItemCubit>(row.cubit);
    final subs = SubsCubit();
    addTearDown(subs.close);
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 面板在「更新全部」开始之前打开，留到它开始以后再选
    await openSheet(tester);
    syncAllFromSubscriptionsPage(context, subs, l10n);
    await waitUntil(tester, () => calls == 1);
    await pickSync(tester, l10n);
    expect(calls, 1, reason: '加入在途的更新，不多抓一次');

    await finish(tester, row, fetch, success: true);

    expect(said, [l10n.a11ySyncAllDone], reason: '「更新全部」结束时说一句汇总，这个订阅不再单独说一句');
  });

  testWidgets('编辑保存排着重抓时从已经打开的面板选「更新订阅」：读屏告诉的是新链接那一次的结果', (tester) async {
    final said = captureAnnouncements(tester);
    final urls = <String>[];
    final fetches = (await tester.runAsync(
      () async => [Completer<SubscriptionFetchResult>(), Completer<SubscriptionFetchResult>()],
    ))!;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) {
        urls.add(profile.url);
        return fetches[urls.length - 1].future;
      },
    );
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 自动更新在抓旧链接；这期间编辑页改了链接并保存：等这一次结束后用新链接重抓
    await openSheet(tester);
    row.cubit.sync(row.id, silent: true);
    await waitUntil(tester, () => urls.length == 1);
    await tester.runAsync(() async {
      final profiles = sl<ProfileRepository>();
      await profiles.updateProfile(profiles.getProfile(row.id)!.copyWith(url: 'https://example.com/new'));
    });
    row.cubit.sync(row.id, rerunIfInFlight: true, toast: false);
    await pickSync(tester, l10n);

    // 旧链接那一次结束：结果丢弃，不算这一次的结果
    await tester.runAsync(() async {
      fetches[0].complete(ok('https://example.com/sub'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitUntil(tester, () => urls.length == 2);
    await tester.pump();
    expect(said, isEmpty, reason: '旧链接那一次的结果被丢弃，不告诉；实际播报了：$said');
    expect(urls.last, 'https://example.com/new');

    // 重抓开始以后再选一次：同一次重抓，不再登记
    syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);
    expect(urls, hasLength(2), reason: '加入在途的重抓，不多抓一次');

    await finish(tester, row, fetches[1], success: false);

    expect(said, hasLength(1), reason: '新链接那一次恰好告诉一次，实际播报了：$said');
    expect(said.single, isNot(l10n.a11ySyncDone));
  });

  testWidgets('别处编辑保存排着重抓（失败会弹提示条）时从订阅页选「更新订阅」：重抓失败不弹提示条', (tester) async {
    final urls = <String>[];
    final fetches = (await tester.runAsync(
      () async => [Completer<SubscriptionFetchResult>(), Completer<SubscriptionFetchResult>()],
    ))!;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) {
        urls.add(profile.url);
        return fetches[urls.length - 1].future;
      },
    );
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 自动更新在抓旧链接；别的页面改了链接并保存（那一方失败时要弹提示条）
    row.cubit.sync(row.id, silent: true);
    await waitUntil(tester, () => urls.length == 1);
    await tester.runAsync(() async {
      final profiles = sl<ProfileRepository>();
      await profiles.updateProfile(profiles.getProfile(row.id)!.copyWith(url: 'https://example.com/new'));
    });
    row.cubit.sync(row.id, rerunIfInFlight: true);
    // 订阅页上选「更新订阅」：加入排着的重抓
    syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);

    await tester.runAsync(() async {
      fetches[0].complete(ok('https://example.com/sub'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await waitUntil(tester, () => urls.length == 2);
    await finish(tester, row, fetches[1], success: false);

    expect(find.byType(SnackBar), findsNothing, reason: '订阅页上的更新失败只在条目里留一行，不弹提示条');
  });

  testWidgets('别处发起、失败会弹提示条的更新还没结束时从订阅页选「更新订阅」：失败不弹提示条', (tester) async {
    final fetch = (await tester.runAsync(() async => Completer<SubscriptionFetchResult>()))!;
    var calls = 0;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) {
        calls++;
        return fetch.future;
      },
    );
    final context = tester.element(find.byType(SubscriptionItem));
    final l10n = S.of(context);

    // 别的页面保存后直接开始更新（那一方失败时要弹提示条）；订阅页上选「更新订阅」加入它
    row.cubit.sync(row.id, rerunIfInFlight: true);
    await waitUntil(tester, () => calls == 1);
    syncFromSubscriptionsPage(context, row.cubit, row.id, l10n);
    expect(calls, 1, reason: '加入在途的更新，不多抓');

    await finish(tester, row, fetch, success: false);

    expect(find.byType(SnackBar), findsNothing, reason: '订阅页上的更新失败只在条目里留一行，不弹提示条');
  });

  testWidgets('一次更新结束之后再从面板选「更新订阅」：再抓一次，结束后再告诉一次结果', (tester) async {
    final said = captureAnnouncements(tester);
    var calls = 0;
    final fetches = (await tester.runAsync(
      () async => [Completer<SubscriptionFetchResult>(), Completer<SubscriptionFetchResult>()],
    ))!;
    final row = await pumpSubscriptionRow(
      tester,
      fetcher: (profile) => fetches[calls++].future,
    );
    final l10n = S.of(tester.element(find.byType(SubscriptionItem)));

    await openSheet(tester);
    await pickSync(tester, l10n);
    await waitUntil(tester, () => calls == 1);
    await finish(tester, row, fetches[0], success: false);
    expect(said, hasLength(1), reason: '第一次更新结束，实际播报了：$said');

    await openSheet(tester);
    await pickSync(tester, l10n);
    await waitUntil(tester, () => calls == 2);
    await finish(tester, row, fetches[1], success: true);
    expect(calls, 2);
    expect(said, hasLength(2), reason: '上一次的登记不能留到下一次更新，实际播报了：$said');
    expect(said.last, l10n.a11ySyncDone);
  });
}

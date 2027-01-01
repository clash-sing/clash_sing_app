import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show CoreStorage, CsSettingsStorage, ProxyStarted, SingBox, SubscriptionFetchResult;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/recording_vpn_bloc.dart';

/// 最小可直解的 sing-box JSON（与插件 fetchAndParse 测试同款，不触发模板修复路径）。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    SettingsStorage.mockInit();
    db = AppDatabase(NativeDatabase.memory());
    tmpDir = await Directory.systemTemp.createTemp('subs_cubit_test');
    repo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    // delete 链路经 sl 取 ProfileCubit / SubscriptionItemCubit
    sl.registerLazySingleton<VpnBloc>(() => VpnBloc(singBox: NoopFlutterSingBox()));
  });

  tearDown(() async {
    sl.reset();
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<int> addProfile(String name) =>
      repo.addProfile(entry: _entryOf(name), configJson: kMinimalConfigJson);

  test('构造时读取本地订阅 id 列表', () async {
    final aId = await addProfile('A');
    final bId = await addProfile('B');
    final cubit = SubsCubit();
    addTearDown(cubit.close);

    expect(cubit.state.profileIds, [aId, bId]);
  });

  test('reload 重新读取列表', () async {
    final aId = await addProfile('A');
    final cubit = SubsCubit();
    addTearDown(cubit.close);

    final bId = await addProfile('B');
    cubit.reload();

    expect(cubit.state.profileIds, [aId, bId]);
  });

  test('delete 非选中订阅：行删除且列表移除', () async {
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final itemCubit = SubscriptionItemCubit();
    addTearDown(itemCubit.close);
    sl.registerLazySingleton<SubscriptionItemCubit>(() => itemCubit);

    final aId = await addProfile('A');
    final bId = await addProfile('B');
    final cubit = SubsCubit();
    addTearDown(cubit.close);

    SettingsStorage()
      ..rememberSelectedOutbounds(bId, {'proxy': 'node-b'})
      ..rememberSelectedOutbounds(aId, {'proxy': 'node-a'});

    await cubit.delete(bId);

    expect(repo.getProfile(bId), isNull);
    expect(cubit.state.profileIds, [aId]);
    expect(SettingsStorage().everSelectedOutboundsFor(bId), isNull, reason: '节点名不留下');
    expect(SettingsStorage().everSelectedOutboundsFor(aId), {'proxy': 'node-a'});
  });

  // 连着时，当前订阅的新内容会让内核重启，这时正在下载的那一个会中断
  // 没连着时不会，按列表的顺序
  for (final connected in [true, false]) {
    test(connected ? '更新全部：连着时当前订阅最后下载，结果仍按列表的顺序' : '更新全部：没连着时按列表的顺序下载', () async {
      CsSettingsStorage.mockInit();
      CoreStorage.mockInit();
      resetDownloadPolicyChain();
      mockPathProviderChannel(tmpDir.path);
      final vpn = RecordingVpnBloc();
      addTearDown(vpn.close);
      if (connected) vpn.push(const VpnState(proxyState: ProxyStarted()));
      sl.unregister<VpnBloc>();
      sl.registerSingleton<VpnBloc>(vpn);
      final aId = await addProfile('A');
      final bId = await addProfile('B');
      final cId = await addProfile('C');
      await repo.selectProfile(aId);
      final downloads = <int>[];
      final items = SubscriptionItemCubit(
        fetcher: (profile) => withDownloadPolicy(
          profile: profile,
          download: () async {
            downloads.add(profile.id);
            if (profile.id == aId) throw const SocketException('Connection refused');
            return SubscriptionFetchResult(
              subscribeUrl: profile.url,
              name: profile.name,
              webPageUrl: '',
              lastUpdated: 0,
              outboundsCount: 1,
              isLocalFile: false,
              userInfo: null,
              singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
            );
          },
        ),
      );
      addTearDown(items.close);
      sl.registerSingleton<SubscriptionItemCubit>(items);
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerSingleton<ProfileCubit>(profileCubit);
      final cubit = SubsCubit();
      addTearDown(cubit.close);
      // 列表里只有看得见的条目读过文件
      await items.ensureLoaded(aId);

      expect(await cubit.syncAll(toast: false), [false, true, true]);
      expect(downloads, connected ? [bId, cId, aId] : [aId, bId, cId]);
    });
  }

  test('更新全部：订阅文件读完以前再点一次，下载失败后条目仍留着原来的配置', () async {
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    mockPathProviderChannel(tmpDir.path);
    final aId = await addProfile('A');
    final bId = await addProfile('B');
    final downloads = <int>[];
    final release = Completer<void>();
    final items = SubscriptionItemCubit(
      fetcher: (profile) async {
        downloads.add(profile.id);
        await release.future;
        throw const SocketException('Connection refused');
      },
    );
    addTearDown(items.close);
    sl.registerSingleton<SubscriptionItemCubit>(items);
    final cubit = SubsCubit();
    addTearDown(cubit.close);
    final allRead = items.stream.firstWhere(
      (s) => [aId, bId].every((id) => s.entryOf(id)?.singBox != null),
    );

    final first = cubit.syncAll(toast: false);
    final second = cubit.syncAll(toast: false);
    // 下载在两个条目都读好以后才失败
    await allRead;
    await pumpEventQueue();
    release.complete();

    expect(await first, [false, false]);
    expect(await second, [false, false]);
    expect(downloads, unorderedEquals([aId, bId]), reason: '每个订阅只下载一次');
    for (final id in [aId, bId]) {
      final entry = items.state.entryOf(id);
      expect(entry?.isLoading, isFalse, reason: '更新失败的条目停在加载中');
      expect(entry?.profile?.id, id);
      expect(entry?.singBox?.outbounds, hasLength(3), reason: '原来的配置还在');
      expect(entry?.failure, SyncFailure.unreachable);
    }
  });
}

ProfileEntry _entryOf(String name) => ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: 'https://example.com/$name',
    );

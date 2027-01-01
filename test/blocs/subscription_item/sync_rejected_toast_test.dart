import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show ConfigRejectedException, SelectedNodeRejectedException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_path_provider.dart';

void main() {
  for (final (error, text) in <(Exception, String)>[
    (const ConfigRejectedException(), '更新失败：订阅的配置有错'),
    (const SelectedNodeRejectedException('视频'), '更新失败：代理组「视频」选中的节点配置有错，原来的内容还在。换一个节点后再更新'),
    (
      Exception('Invalid nodes cannot be skipped: route.final references node-b: x (skipped: node-b (vless): x)'),
      '更新失败：节点 node-b 配置有错或不支持',
    ),
  ]) {
    testWidgets('更新失败的提示条写中文的原因，不写异常的原文：$text', (tester) async {
      await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('sync_rejected_toast');
        mockPathProviderChannel(dir.path);
        final db = AppDatabase(NativeDatabase.memory());
        final repo = ProfileRepository(db: db, pathOf: testProfilePathOf(dir.path));
        await repo.ready;
        sl.registerSingleton<ProfileRepository>(repo);
        addTearDown(() async {
          sl.reset();
          await db.close();
          await dir.delete(recursive: true);
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('zh'),
          localizationsDelegates: const [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const Scaffold(),
        ),
      );
      final cubit = SubscriptionItemCubit(fetcher: (_) async => throw error);
      addTearDown(cubit.close);
      await tester.runAsync(() async {
        final id = await sl<ProfileRepository>().addProfile(
          entry: const ProfileEntry(id: 0, userOrder: 0, name: '示例订阅', url: 'https://example.com/sub'),
          configJson: '{"dns":{},"inbounds":[],"outbounds":[{"type":"direct","tag":"direct"}],"route":{}}',
        );
        await cubit.sync(id);
      });
      await tester.pump();

      expect(find.text(text), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });
  }
}

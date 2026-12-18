import 'dart:async';

import 'package:clash_sing_app/main.dart' show scaffoldMessengerKey;
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/tv_mode_helper.dart';

/// 电视上排着的权限说明写的是某一页的事：轮到它时那一页已经退出了就不显示，接着看再后面的一条。
/// 没有说是哪一页的、那一页还在的，照常先后显示。
void main() {
  tearDown(resetTvMode);

  Future<BuildContext> pumpHome(WidgetTester tester) async {
    await setTvMode(true);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    late BuildContext home;
    await tester.pumpWidget(
      MaterialApp(
        theme: tvTheme(Brightness.light, connected: false),
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Builder(
          builder: (context) {
            home = context;
            return const Scaffold();
          },
        ),
      ),
    );
    // 排着的说明是静态的：先清掉，前一条测试中途失败时留下的不带进来
    SnackBarUtil.show('清空');
    scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
    await tester.pump();
    return home;
  }

  Future<void> wait(WidgetTester tester, int milliseconds) async {
    for (var left = milliseconds; left > 0; left -= 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// 在 [home] 上面打开一页，返回那一页的 context
  Future<BuildContext> openPage(WidgetTester tester, BuildContext home) async {
    late BuildContext page;
    unawaited(
      Navigator.of(home).push(
        MaterialPageRoute<void>(
          builder: (context) {
            page = context;
            return const Scaffold();
          },
        ),
      ),
    );
    await wait(tester, 600);
    return page;
  }

  Future<void> exit(WidgetTester tester, BuildContext page) async {
    Navigator.of(page).pop();
    await wait(tester, 600);
    expect(page.mounted, isFalse);
  }

  // 很短的一句留 5 秒
  const oneNotice = 5200;

  testWidgets('排着的说明所属的页面退出了：轮到它时不显示，后来的说明照常马上显示', (tester) async {
    final home = await pumpHome(tester);
    SnackBarUtil.showPermissionNotice('说明一');
    final page = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: page);
    await exit(tester, page);
    expect(find.text('说明一'), findsOneWidget);

    await wait(tester, oneNotice);
    expect(find.text('说明一'), findsNothing);
    expect(find.text('说明二'), findsNothing, reason: '页面已经退出，它的说明不该再显示');
    expect(find.byType(SnackBar), findsNothing);

    SnackBarUtil.showPermissionNotice('说明三');
    await wait(tester, 300);
    expect(find.text('说明三'), findsOneWidget);
    await wait(tester, oneNotice);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (name, withContext) in const [('没有说是哪一页的', false), ('所属页面还在的', true)]) {
    testWidgets('退出的页面的说明后面还排着一条$name：由它接上', (tester) async {
      final home = await pumpHome(tester);
      SnackBarUtil.showPermissionNotice('说明一');
      final page = await openPage(tester, home);
      SnackBarUtil.showPermissionNotice('说明二', context: page);
      SnackBarUtil.showPermissionNotice('说明三', context: withContext ? home : null);
      await exit(tester, page);

      await wait(tester, oneNotice);
      expect(find.text('说明二'), findsNothing, reason: '页面已经退出，它的说明不该再显示');
      expect(find.text('说明三'), findsOneWidget);
      await wait(tester, oneNotice);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('连着几条说明所属的页面都退出了：全部跳过', (tester) async {
    final home = await pumpHome(tester);
    SnackBarUtil.showPermissionNotice('说明一');
    final page = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: page);
    SnackBarUtil.showPermissionNotice('说明三', context: page);
    SnackBarUtil.showPermissionNotice('说明四');
    await exit(tester, page);

    await wait(tester, oneNotice);
    expect(find.text('说明四'), findsOneWidget, reason: '页面已经退出，它的说明不该再显示');
    await wait(tester, oneNotice);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('页面退出后重新打开、又排同一句：轮到时显示一次', (tester) async {
    final home = await pumpHome(tester);
    SnackBarUtil.showPermissionNotice('说明一');
    final before = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: before);
    await exit(tester, before);
    final after = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: after);

    await wait(tester, oneNotice);
    expect(find.text('说明二'), findsOneWidget, reason: '重新打开的页面还在，它的说明应照常显示');
    await wait(tester, oneNotice);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('前一页还在退出的动画里就重新打开、又排同一句：轮到时显示一次', (tester) async {
    final home = await pumpHome(tester);
    SnackBarUtil.showPermissionNotice('说明一');
    final before = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: before);
    Navigator.of(before).pop();
    late BuildContext after;
    unawaited(
      Navigator.of(home).push(
        MaterialPageRoute<void>(
          builder: (context) {
            after = context;
            return const Scaffold();
          },
        ),
      ),
    );
    await tester.pump();
    expect(before.mounted, isTrue);
    SnackBarUtil.showPermissionNotice('说明二', context: after);
    await wait(tester, 600);
    expect(before.mounted, isFalse);

    await wait(tester, oneNotice);
    expect(find.text('说明二'), findsOneWidget, reason: '重新打开的页面还在，它的说明应照常显示');
    await wait(tester, oneNotice);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('两处排了同一句、后一处的页面退出了：前一处还在，显示一次', (tester) async {
    final home = await pumpHome(tester);
    SnackBarUtil.showPermissionNotice('说明一');
    SnackBarUtil.showPermissionNotice('说明二', context: home);
    final page = await openPage(tester, home);
    SnackBarUtil.showPermissionNotice('说明二', context: page);
    await exit(tester, page);

    await wait(tester, oneNotice);
    expect(find.text('说明二'), findsOneWidget);
    await wait(tester, oneNotice);
    expect(find.byType(SnackBar), findsNothing);
  });
}

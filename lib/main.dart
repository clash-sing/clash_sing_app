import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:mmkv/mmkv.dart';
import 'dart:io' as io;
import 'package:path/path.dart' as p;

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  io.Directory? mmkvDir;
  if (io.Platform.isWindows) {
    final storageDir = await ProfileStorage().getStorageDirectory();
    mmkvDir = io.Directory(p.join(storageDir.path, 'mmkv'));
  }
  final rootDir = await MMKV.initialize(rootDir: mmkvDir?.path);
  debugPrint('MMKV for flutter with rootDir = $rootDir');
  await PubspecReader().init();
  await FlutterSingBox().init();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      scaffoldMessengerKey: scaffoldMessengerKey,
      onGenerateTitle: (context) => S.of(context).appTitle,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ref.watch(themeProvider), // Changed to themeProvider
      locale: ref.watch(localeProvider),
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      routerConfig: AppRouter().router,
    );
  }
}

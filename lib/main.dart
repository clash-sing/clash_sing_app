import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/vm/locale_notifier.dart';
import 'package:clash_sing_app/src/vm/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:mmkv/mmkv.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final rootDir = await MMKV.initialize();
  debugPrint('MMKV for flutter with rootDir = $rootDir');
  await FlutterSingBox().init();
  runApp(const ProviderScope(
    child: MyApp(),
  ));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  void _providersAliveCheck(WidgetRef ref) {
    // 检测 Provider 是否存活
    ref.read(proxyStateStreamProvider);
    ref.read(clashModeStreamProvider);
    ref.read(groupStreamProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _providersAliveCheck(ref);

    return MaterialApp.router(
      scaffoldMessengerKey: scaffoldMessengerKey,
      onGenerateTitle: (context) {
        return S.of(context).appName;
      },
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ref.watch(themeProvider), // Changed to themeProvider
      locale: ref.watch(localeProvider),
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale != null) {
          for (var supportedLocale in supportedLocales) {
            if (supportedLocale.languageCode == locale.languageCode
                && supportedLocale.countryCode == locale.countryCode
                && supportedLocale.scriptCode == locale.scriptCode) {
              return supportedLocale;
            }
          }
        }
        return null;
      },
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en'),
        Locale('zh'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ],
      routerConfig: AppRouter().router,
    );
  }
}

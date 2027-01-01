import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的阴影：颜色取当前主题的阴影色，各处只按原来的深浅调透明度。
void main() {
  group('主题的阴影色', () {
    for (final brightness in Brightness.values) {
      for (final connected in [false, true]) {
        test('${brightness.name}，${connected ? '已连接' : '未连接'}：阴影不比页面底色亮', () {
          final tone = AppTone.resolve(brightness, connected: connected, desktop: true);
          // 比页面亮的「阴影」在深色下是一层发灰的光，不是压暗
          expect(tone.shadow.computeLuminance(), lessThanOrEqualTo(tone.page.computeLuminance()));
          expect(tone.shadow.a, 1.0);
        });
      }
    }

    test('主题渐变时阴影色跟着渐变', () {
      final light = AppTone.resolve(Brightness.light, connected: false);
      final dark = AppTone.resolve(Brightness.dark, connected: false);
      expect(light.lerp(dark, 0.5).shadow, Color.lerp(light.shadow, dark.shadow, 0.5));
    });
  });

  group('菜单的阴影（Material 的 elevation 用主题的 colorScheme.shadow）', () {
    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}：鼠标操作的平台取主题的阴影色', (tester) async {
        final tone = AppTone.resolve(brightness, connected: false);
        expect(appTheme(brightness, connected: false).colorScheme.shadow, tone.shadow);
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

      testWidgets('${brightness.name}：触控的平台不变，仍是黑色', (tester) async {
        expect(appTheme(brightness, connected: false).colorScheme.shadow, const Color(0xFF000000));
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }
  });

  Future<void> open(WidgetTester tester, ThemeData theme, void Function(BuildContext context) onOpen) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: const [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => onOpen(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final (name, theme) in [('浅色', lightTheme), ('深色', darkTheme)]) {
    group(name, () {
      final windows = TargetPlatformVariant.only(TargetPlatform.windows);

      testWidgets('连接开关滑块的阴影取主题的阴影色', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            localizationsDelegates: const [S.delegate, ...GlobalMaterialLocalizations.delegates],
            supportedLocales: S.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: Center(
                child: ConnectSwitch(phase: ConnectionPhase.idle, onTap: () {}),
              ),
            ),
          ),
        );
        final knob = tester
            .widgetList<Container>(
              find.descendant(of: find.byKey(const ValueKey('connect-switch-track')), matching: find.byType(Container)),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .singleWhere((d) => d.boxShadow != null);
        final tone = AppTone.of(tester.element(find.byType(ConnectSwitch)));
        expect(knob.boxShadow!.single.color.toARGB32(), tone.shadow.withValues(alpha: 0.2).toARGB32());
      }, variant: windows);

      testWidgets('表单对话框的阴影取主题的阴影色', (tester) async {
        await open(
          tester,
          theme,
          (context) =>
              Navigator.of(context).push(const DesktopDialogPage<void>(child: Text('form')).createRoute(context)),
        );
        final panel = find.byKey(const ValueKey('desktop-dialog-panel'));
        final box = tester.widget<DecoratedBox>(panel).decoration as BoxDecoration;
        final tone = AppTone.of(tester.element(panel));
        expect(box.boxShadow!.single.color.toARGB32(), tone.shadow.withValues(alpha: 0.25).toARGB32());
      }, variant: windows);

      testWidgets('小对话框的阴影取主题的阴影色', (tester) async {
        await open(
          tester,
          theme,
          (context) => showDesktopDialog<void>(
            context,
            builder: (_) => const DesktopPanel(name: 'sample', title: '示例订阅'),
          ),
        );
        final panel = find.byKey(const ValueKey('sample-panel'));
        final tone = AppTone.of(tester.element(panel));
        expect(tester.widget<Material>(panel).shadowColor!.toARGB32(), tone.shadow.withValues(alpha: 0.4).toARGB32());
      }, variant: windows);

      testWidgets('选项面板的阴影取主题的阴影色', (tester) async {
        await open(
          tester,
          theme,
          (context) => showPanelSheet<void>(context, builder: (_) => const SizedBox(height: 120, child: Text('选项'))),
        );
        final panel = find.byKey(const ValueKey('panel-dialog'));
        final tone = AppTone.of(tester.element(panel));
        expect(tester.widget<Material>(panel).shadowColor!.toARGB32(), tone.shadow.withValues(alpha: 0.4).toARGB32());
      }, variant: windows);
    });
  }
}

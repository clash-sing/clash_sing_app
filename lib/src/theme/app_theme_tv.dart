import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'app_tone.dart';

/// TV 用的主题：和手机同一套（同一组色调、字体、形状），只换掉 TV 上不一样的几处。
///
/// - 焦点：Material 控件自己的焦点只是一层很淡的底色，隔着三米看不出来。TV 上能拿焦点的东西
///   都自己画焦点框（`TvSurface`），这里把框架的那一层去掉，不叠两种表示。
/// - 字号：对话框、列表行按 TV 的字阶放大。
/// - 对话框：描一道边，压暗的页面上也看得出对话框的边界。
///
/// [connected] 决定用未连接还是已连接的那一组色调（根部按连接状态切换，见 `TvRoot`）。
ThemeData tvTheme(Brightness brightness, {required bool connected}) => _cache.putIfAbsent(
  (brightness, connected),
  () => _build(appTheme(brightness, connected: connected)),
);

final Map<(Brightness, bool), ThemeData> _cache = {};

ThemeData _build(ThemeData base) {
  final tone = base.extension<AppTone>()!;
  final text = base.textTheme;
  return base.copyWith(
    focusColor: const Color(0x00000000),
    // 遥控器没有悬停，也没有点按的水波
    hoverColor: const Color(0x00000000),
    splashFactory: NoSplash.splashFactory,
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: tone.page,
      // 对话框背后的页面被压暗以后，和对话框的底色很近（深色时几乎一样），看不出对话框的边。
      // 描一道边，不用阴影（模糊阴影在弱的电视盒子上很费）
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(28)),
        side: BorderSide(color: tone.bar, width: 2),
      ),
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: tone.ink),
      insetPadding: const EdgeInsets.symmetric(horizontal: 80, vertical: 32),
    ),
    listTileTheme: base.listTileTheme.copyWith(
      titleTextStyle: base.listTileTheme.titleTextStyle?.copyWith(fontSize: TvStyle.body, fontWeight: FontWeight.w600),
      minTileHeight: TvStyle.hitExtent,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: const StadiumBorder(),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      side: BorderSide(color: tone.mut, width: 2),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? tone.sel : null),
      checkColor: WidgetStateProperty.all(tone.onSel),
    ),
  );
}

/// TV 的浅色、深色主题（未连接那一组；连上以后由根部换成已连接的那一组）。
final ThemeData tvLightTheme = tvTheme(Brightness.light, connected: false);
final ThemeData tvDarkTheme = tvTheme(Brightness.dark, connected: false);

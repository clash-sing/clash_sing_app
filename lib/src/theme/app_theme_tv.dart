import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'app_tone.dart';

/// TV 用的主题：和手机同一套（同一组色调、字体、形状），只换掉 TV 上不一样的几处。
///
/// - 焦点：Material 控件自己的焦点只是一层很淡的底色，隔着三米看不出来。TV 上能拿焦点的东西
///   都自己画焦点框（`TvSurface`），这里把框架的那一层去掉，不叠两种表示。
/// - 左侧导航：深蓝的胶囊标当前页，和手机底部栏的选中项一样。
/// - 字号：对话框、列表行按 TV 的字阶放大。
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
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: const Color(0x00000000),
      elevation: 0,
      // 当前页的深蓝胶囊和焦点框由各入口的图标自己画（见 MainPageTv），框架的指示块不用
      useIndicator: false,
      selectedIconTheme: IconThemeData(color: tone.onSel, size: 26),
      unselectedIconTheme: IconThemeData(color: tone.mut, size: 26),
      selectedLabelTextStyle: text.labelLarge?.copyWith(fontSize: TvStyle.label, fontWeight: FontWeight.w700, color: tone.ink),
      unselectedLabelTextStyle: text.labelLarge?.copyWith(fontSize: TvStyle.label, fontWeight: FontWeight.w500, color: tone.mut),
      labelType: NavigationRailLabelType.all,
    ),
    dialogTheme: base.dialogTheme.copyWith(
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

import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_theme_tv.dart';
import 'app_tone.dart';

// 视觉系统：没连是带一点蓝的灰，连上是品牌蓝；面板拼成大圆角矩形；选中只有深蓝一种样子。
// 颜色定义在 app_tone.dart，这里只把它接到 Material 的各个组件上。

// NotoColorEmoji 由 EmojiFontLoader、Windows 的中文字体 CsSansSC 由 CjkFontLoader 在启动时注册，
// Segoe UI Emoji 兜底：字体文件缺失时 emoji 退化为单色而非消失。
// Android/iOS 系统自带 emoji 回退，无需处理。
// 鼠标操作的平台（Windows、macOS、Linux）这张表同时写明汉字用哪个字体（Windows 简体先用随包的
// CsSansSC，没注册上时落到微软雅黑），见 DesktopLook.fontFallback。
final TargetPlatform? _desktopHost = io.Platform.isWindows
    ? TargetPlatform.windows
    : io.Platform.isMacOS
    ? TargetPlatform.macOS
    : io.Platform.isLinux
    ? TargetPlatform.linux
    : null;
final List<String> _emojiFallback = _desktopHost == null ? const <String>[] : DesktopLook.fontFallback(_desktopHost);
// 繁体界面的那一份：汉字换成繁体的系统字体
final List<String> _emojiFallbackHant = _desktopHost == null
    ? const <String>[]
    : DesktopLook.traditionalFontFallback(_desktopHost);

/// 大数、延迟这类「一眼要读到的数」的样式：特粗、等宽数字。
abstract final class AppType {
  // 手机端的字阶：只有这六档。相邻两档至少差 1，差半号的（10.5、12.5）人眼分不出是
  // 有意的层级还是没对齐，已经并掉。新写的界面从这里取；`test/ui/type_scale_test.dart`
  // 守着手机端源码里写成数字的 fontSize 不出这六档。

  /// 最小的字：角标、图表刻度、「当前」徽标。
  static const double s10 = 10;

  /// 小字：读数的标签、说明、读数类胶囊。
  static const double s11 = 11;

  /// 次要的一行：副标题、状态说明。
  static const double s12 = 12;

  /// 标签与动作：代理组标签、动作类胶囊。
  static const double s13 = 13;

  /// 正文：节点名、设置项、输入框。
  static const double s14 = 14;

  /// 标题：应用名、状态词、页内标题。
  static const double s16 = 16;

  /// 比常规重一档、又不到粗体的字（没选中的节点名）。Windows 上汉字只有常规和粗体两档：写 500 时汉字
  /// 落到 400、数字是 500，同一个名字里数字比汉字粗，所以用 400。
  static FontWeight get medium =>
      defaultTargetPlatform == TargetPlatform.windows ? FontWeight.w400 : FontWeight.w500;

  /// [tabular]：每个数字一样宽，读数在变的时候不左右晃。不常变的大读数传 false：等宽时「1」的
  /// 左边留着一截空，和下面的说明字对不齐。
  static TextStyle numerals({
    required double fontSize,
    Color? color,
    double height = 1.05,
    bool tabular = true,
  }) {
    return TextStyle(
      fontSize: fontSize,
      height: height,
      color: color,
      // 加宽的特粗数字（Roboto Flex，宽度 112）
      fontFamily: 'RobotoFlexWide',
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
      fontFeatures: [if (tabular) const FontFeature.tabularFigures() else const FontFeature.proportionalFigures()],
    );
  }
}

AppColors _appColors(AppTone t) => AppColors(
  latencyLow: t.fast,
  latencyMedium: t.medium,
  latencyHigh: t.slow,
  latencyError: t.bad,
  latencyUnknown: t.mut,
  // 绿色只留给延迟：普通日志用正文色，警告琥珀，错误红
  logInfo: t.ink,
  logDebug: t.mut,
  logWarn: t.medium,
  logError: t.bad,
  downloadSpeed: t.ink,
  uploadSpeed: t.ink,
  // 旧界面的「已连接」绿色。现在没有读它的地方，字段是必填的，给同一个绿
  connected: t.fast,
);

ColorScheme _scheme(Brightness brightness, AppTone t) => ColorScheme(
  brightness: brightness,
  primary: t.sel,
  onPrimary: t.onSel,
  // 界面自己的控件不用它（选中一律是 primary 的深蓝）；留给用到它的 Material 控件：要和面板底色（card）分得开，上面的字仍是 ink
  primaryContainer: t.bar,
  onPrimaryContainer: t.ink,
  secondary: t.sel,
  onSecondary: t.onSel,
  secondaryContainer: t.card,
  onSecondaryContainer: t.ink,
  tertiary: t.fast,
  onTertiary: t.page,
  error: t.bad,
  onError: t.page,
  errorContainer: t.card,
  onErrorContainer: t.bad,
  surface: t.page,
  onSurface: t.ink,
  onSurfaceVariant: t.mut,
  surfaceBright: t.page,
  surfaceDim: t.card,
  surfaceContainerLowest: t.page,
  surfaceContainerLow: t.card,
  surfaceContainer: t.card,
  surfaceContainerHigh: t.bar,
  surfaceContainerHighest: t.bar,
  outline: t.mut,
  outlineVariant: t.track,
  inverseSurface: t.ink,
  onInverseSurface: t.page,
  inversePrimary: t.onSel,
  // 鼠标操作的平台：右键菜单、文字菜单、下拉菜单走 Material 的 elevation，阴影和对话框一样取主题的阴影色。
  // 触控的平台不变
  shadow: isDesktopPlatform ? t.shadow : const Color(0xFF000000),
  scrim: const Color(0xFF000000),
  surfaceTint: const Color(0x00000000),
);

TextTheme _textTheme(ColorScheme scheme, {bool traditional = false}) {
  final base = ThemeData(brightness: scheme.brightness).textTheme;
  TextStyle? bold(TextStyle? style) =>
      style?.copyWith(fontWeight: FontWeight.w700);
  return base
      .copyWith(
        headlineLarge: bold(base.headlineLarge),
        headlineMedium: bold(base.headlineMedium),
        headlineSmall: bold(base.headlineSmall),
        titleLarge: bold(base.titleLarge),
        titleMedium: bold(base.titleMedium),
        titleSmall: bold(base.titleSmall),
        labelLarge: bold(base.labelLarge),
      )
      .apply(
        // 拉丁字符和数字用 Roboto Flex（只打包了这部分），中文落到回退表里的中文字体
        fontFamily: 'RobotoFlex',
        fontFamilyFallback: traditional ? _emojiFallbackHant : _emojiFallback,
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      );
}

ThemeData _buildTheme(
  Brightness brightness,
  AppTone tone,
  DesktopTone desktop, {
  bool traditional = false,
  bool scrollbarsAlwaysShown = false,
}) {
  final sheet = isDesktopPlatform ? tone : tone.sheet(brightness);
  final scheme = _scheme(brightness, tone);
  final textTheme = _textTheme(scheme, traditional: traditional);
  final fallback = traditional ? _emojiFallbackHant : _emojiFallback;
  const stadium = StadiumBorder();
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  OutlineInputBorder inputBorder(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color, width: width),
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'RobotoFlex',
    // 二级页面的转场用框架给 Android 的默认：新页面从右边淡入滑进来；
    // Android 13 以上拖动返回手势时页面跟手预览（预测性返回）。不要换成自己写的转场。
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // 不用快照：下面那一页的底部栏要跟着转场往下退，快照会把它冻住
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(allowSnapshotting: false),
        // 表里缺的平台会退回 Zoom：苹果平台原来是 Cupertino，写明保持不变
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    colorScheme: scheme,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    scaffoldBackgroundColor: tone.page,
    splashFactory: InkSparkle.splashFactory,
    extensions: <ThemeExtension<dynamic>>[tone, desktop, _appColors(tone)],
    appBarTheme: AppBarTheme(
      backgroundColor: tone.page,
      foregroundColor: tone.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: tone.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    dividerTheme: DividerThemeData(color: tone.track, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      // 鼠标操作的平台：行用箭头光标，和别的行、按钮一样（手形只给文字链接）。触控的平台不改
      mouseCursor: WidgetStateProperty.resolveWith((_) => isDesktopPlatform ? SystemMouseCursors.basic : null),
      iconColor: tone.ink,
      // 和拼块里的字一致：标题 14 粗体，说明 11 灰字。
      // 这两个样式不和 textTheme 合并，回退表要自己带上，汉字才和别处落到同一个中文字体
      titleTextStyle: TextStyle(
        fontFamily: 'RobotoFlex',
        fontFamilyFallback: fallback,
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: tone.ink,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'RobotoFlex',
        fontFamilyFallback: fallback,
        fontSize: 11,
        height: 1.35,
        color: tone.mut,
      ),
      contentPadding: const EdgeInsets.only(left: 18, right: 12),
      minVerticalPadding: 10,
      minTileHeight: 52,
      horizontalTitleGap: 12,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: stadium,
        // 按下是缩小（PressScale），不要水波纹
        splashFactory: NoSplash.splashFactory,
        backgroundColor: tone.sel,
        foregroundColor: tone.onSel,
        textStyle: textTheme.labelLarge,
      ).copyWith(
        // 鼠标操作的平台，键盘焦点：深蓝的底上一圈反色的边（默认只叠一层很淡的颜色，看不出来）
        side: !isDesktopPlatform
            ? null
            : WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused) ? BorderSide(color: tone.onSel, width: 2) : null,
              ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        minimumSize: const Size(64, 48),
        shape: stadium,
        backgroundColor: tone.sel,
        foregroundColor: tone.onSel,
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: stadium,
        foregroundColor: tone.ink,
        backgroundColor: tone.card,
        side: BorderSide.none,
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: stadium,
        foregroundColor: tone.ink,
        textStyle: textTheme.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: tone.ink,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      backgroundColor: tone.sel,
      foregroundColor: tone.onSel,
      shape: const CircleBorder(),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? tone.onSel : tone.mut,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? tone.sel : Colors.transparent,
      ),
      // 关闭态靠灰色描边看得见
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.transparent : tone.mut,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: tone.ink,
        backgroundColor: tone.card,
        selectedBackgroundColor: tone.sel,
        selectedForegroundColor: tone.onSel,
        side: BorderSide.none,
        textStyle: textTheme.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: stadium,
      side: BorderSide.none,
      backgroundColor: tone.card,
      selectedColor: tone.sel,
      labelStyle: textTheme.labelLarge,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: tone.ink,
      unselectedLabelColor: tone.mut,
      labelStyle: textTheme.titleSmall,
      unselectedLabelStyle: textTheme.titleSmall?.copyWith(fontWeight: AppType.medium),
      indicatorColor: tone.sel,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: tone.card,
      border: inputBorder(Colors.transparent, 0),
      enabledBorder: inputBorder(Colors.transparent, 0),
      focusedBorder: inputBorder(tone.sel, 2),
      errorBorder: inputBorder(tone.bad, 1),
      focusedErrorBorder: inputBorder(tone.bad, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    ),
    dialogTheme: DialogThemeData(
      elevation: 0,
      backgroundColor: sheet.page,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: textTheme.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      elevation: 0,
      backgroundColor: sheet.page,
      modalBarrierColor: tone.scrim,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    // 鼠标操作的平台：鼠标停一会儿才出提示，扫过一排图标键时不逐个弹出来
    tooltipTheme: isDesktopPlatform ? const TooltipThemeData(waitDuration: Duration(milliseconds: 500)) : null,
    // 鼠标操作的平台：滚动条平时也看得见，鼠标停在上面、拖着时更深（默认的平时只有一成，几乎看不出）
    scrollbarTheme: isDesktopPlatform
        ? ScrollbarThemeData(
            thumbVisibility: scrollbarsAlwaysShown ? const WidgetStatePropertyAll(true) : null,
            thumbColor: WidgetStateProperty.resolveWith(
              (states) => tone.ink.withValues(
                alpha: states.contains(WidgetState.dragged)
                    ? 0.65
                    : states.contains(WidgetState.hovered)
                    ? 0.55
                    : 0.3,
              ),
            ),
          )
        : null,
    popupMenuTheme: PopupMenuThemeData(
      elevation: 2,
      // 鼠标操作的平台、深色：菜单的面比后面的内容面亮一档，再加一圈细边
      color: isDesktopPlatform && tone.page.computeLuminance() < 0.2 ? DesktopLook.group(tone) : tone.page,
      shape: isDesktopPlatform ? rounded.copyWith(side: DesktopLook.edge(tone)) : rounded,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // 手机端底部有悬浮的导航和电源键：提示条浮在它们上面，不盖住电源键
      insetPadding: const EdgeInsets.fromLTRB(14, 0, 14, 92),
      backgroundColor: tone.ink,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: tone.page),
      actionTextColor: tone.page,
      shape: stadium,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tone.sel,
      linearTrackColor: tone.track,
      circularTrackColor: tone.track,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: tone.sel,
      selectionColor: tone.sel.withValues(alpha: 0.25),
      selectionHandleColor: tone.sel,
    ),
  );
}

/// 一套完整的主题。[connected] 决定用未连接还是已连接的那一组色调。
/// 明暗、是否连接、是否繁体的每种组合用到时建一次并缓存：同一份主题每次拿到的是同一个对象，
/// 根部的 AnimatedTheme 才不会在无关的重建里空跑一遍渐变。
/// 键里带上是不是鼠标操作的平台：主题里有几处按它取值。
final Map<(Brightness, bool, bool, bool, bool), ThemeData> _themes = {};

/// [traditional]：界面语言是繁体中文（只影响鼠标操作的平台上汉字用哪个字体）。
/// [scrollbarsAlwaysShown]：滚动条停着也画（见 `macScrollbarsAlwaysShown`）。
ThemeData appTheme(
  Brightness brightness, {
  required bool connected,
  bool traditional = false,
  bool scrollbarsAlwaysShown = false,
}) => _themes.putIfAbsent(
  (brightness, connected, traditional, scrollbarsAlwaysShown, isDesktopPlatform),
  () => _buildTheme(
    brightness,
    AppTone.resolve(brightness, connected: connected),
    DesktopTone.resolve(brightness, connected: connected),
    traditional: traditional,
    scrollbarsAlwaysShown: scrollbarsAlwaysShown,
  ),
);

final ThemeData lightTheme = appTheme(Brightness.light, connected: false);
final ThemeData darkTheme = appTheme(Brightness.dark, connected: false);

/// 这种形态用哪一套主题（浅色、深色）：TV 用同一套色调上改了焦点、导航和字号的那一套（见 `tvTheme`），其它用手机这一套。
(ThemeData, ThemeData) themesFor({required bool isTv}) =>
    isTv ? (tvLightTheme, tvDarkTheme) : (lightTheme, darkTheme);

import 'package:material_ui/material_ui.dart';

/// 手机端新界面的图标：Material Symbols Rounded 的子集（圆角、线宽 500）。
///
/// 字体在 `assets/fonts/CsSymbols-*.ttf`，只含这里列出的图标；要加图标，
/// 先重新裁剪字体。[CsIcons] 是线框，[CsIconsFilled] 是实心（导航的选中项，桌面日志页的暂停和继续）。
abstract final class CsIcons {
  static const _family = 'CsSymbolsOutline';
  static const IconData home = IconData(0xe9b2, fontFamily: _family);

  /// 经纬线的地球。CsSymbols 里那一个的陆地是实心的，线框的和实心的看不出分别，
  /// 没选中时也比旁边几个描线图标重；所以用 Material 图标字体里的（随框架打包）。
  static const IconData public = Icons.language;
  static const IconData bookmark = IconData(0xe8e7, fontFamily: _family);
  static const IconData playlistAdd = IconData(0xe03b, fontFamily: _family);
  static const IconData settings = IconData(0xe8b8, fontFamily: _family);
  static const IconData add = IconData(0xe145, fontFamily: _family);
  static const IconData arrowBack = IconData(0xe5c4, fontFamily: _family, matchTextDirection: true);
  static const IconData chevronRight = IconData(0xe5cc, fontFamily: _family, matchTextDirection: true);
  static const IconData delete = IconData(0xe92e, fontFamily: _family);
  static const IconData edit = IconData(0xf097, fontFamily: _family);
  static const IconData expandMore = IconData(0xe5cf, fontFamily: _family);
  static const IconData folderOpen = IconData(0xe2c8, fontFamily: _family);
  static const IconData moreHoriz = IconData(0xe5d3, fontFamily: _family);
  static const IconData openInNew = IconData(0xe89e, fontFamily: _family);
  static const IconData power = IconData(0xf8c7, fontFamily: _family);
  static const IconData qrCodeScanner = IconData(0xf206, fontFamily: _family);
  static const IconData refresh = IconData(0xe5d5, fontFamily: _family);
  static const IconData visibility = IconData(0xe8f4, fontFamily: _family);
  static const IconData visibilityOff = IconData(0xe8f5, fontFamily: _family);
  static const IconData speed = IconData(0xe9e4, fontFamily: _family);
  static const IconData sync = IconData(0xe627, fontFamily: _family);
  static const IconData syncProblem = IconData(0xe629, fontFamily: _family);
  static const IconData check = IconData(0xe668, fontFamily: _family);
  static const IconData doneAll = IconData(0xe877, fontFamily: _family);
  static const IconData close = IconData(0xe5cd, fontFamily: _family);
  static const IconData download = IconData(0xf090, fontFamily: _family);
  static const IconData save = IconData(0xe161, fontFamily: _family);
  static const IconData sortByAlpha = IconData(0xe053, fontFamily: _family);
  static const IconData reorder = IconData(0xe8fe, fontFamily: _family);
  static const IconData pause = IconData(0xe034, fontFamily: _family);
  static const IconData playArrow = IconData(0xe037, fontFamily: _family);
  static const IconData filterList = IconData(0xe152, fontFamily: _family);
  static const IconData deleteSweep = IconData(0xe16c, fontFamily: _family);
  static const IconData search = IconData(0xef7a, fontFamily: _family);
  static const IconData contentPaste = IconData(0xe14f, fontFamily: _family);
  static const IconData contentCopy = IconData(0xe14d, fontFamily: _family);
}

abstract final class CsIconsFilled {
  static const _family = 'CsSymbolsFilled';
  static const IconData home = IconData(0xe9b2, fontFamily: _family);
  static const IconData public = IconData(0xe80b, fontFamily: _family);
  static const IconData bookmark = IconData(0xe8e7, fontFamily: _family);
  static const IconData playlistAdd = IconData(0xe03b, fontFamily: _family);
  static const IconData settings = IconData(0xe8b8, fontFamily: _family);
  static const IconData pause = IconData(0xe034, fontFamily: _family);
  static const IconData playArrow = IconData(0xe037, fontFamily: _family);
}

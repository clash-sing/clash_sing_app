import 'package:clash_sing_app/src/common/cjk_font_loader.dart';
import 'package:clash_sing_app/src/common/emoji_font_loader.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart' show WindowFrame;
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 鼠标操作的平台上的「表达」：字体、表面、控件的画法。
///
/// 品牌（深蓝表示选中、底色跟着连接状态换、能按的东西是胶囊、信息的主次）所有平台一样；
/// 这里只定桌面怎么把它画出来。颜色都从 [AppTone] 的角色算出来，不另起一套色值。
abstract final class DesktopLook {
  /// 表（节点、订阅、规则）连同左右的边最宽这么多：窗口再宽，多出来的留在右边，一行的左右两头不隔着整个屏幕。
  /// 表上面那几行的右边跟着表收。
  static const double tableMaxWidth = 880;

  /// 订阅页、规则页的表最宽这么多。这两张表最宽的一列是订阅名、规则内容这种长短不一的字：
  /// 窗口变宽时多出来的给这一列，别的列宽不变，长名字、长网址少截断。再宽（超出一般的全屏）就停住，
  /// 一行的左右两头不隔得太远。
  static const double wideTableMaxWidth = 1280;

  /// 订阅页、规则页顶上一层一层之间（标题、范围切换、输入行、表头）的间距，几处用同一个。
  /// 一层里面的东西（输入行和它下面的说明、窄窗口里折成两行的输入行）靠得比这近。
  static const double layerGap = 12;

  /// 汉字和 emoji 落到哪些字体。拉丁字母和数字用应用自带的品牌字体（和手机一样），汉字用
  /// 系统的（Windows 先用随包的 CsSansSC）；写明是哪一个，不让系统逐字去猜（不写的话 Windows 上汉字不跟着加粗）。
  static List<String> fontFallback([TargetPlatform? platform]) => switch (platform ?? defaultTargetPlatform) {
    // Windows 上汉字先用随包的 CsSansSC（GB2312 子集，见 CjkFontLoader）；子集里没有的字、
    // 或者它没注册上时，落到微软雅黑。
    // Windows 的系统 emoji 字体不画国旗（画成两个字母）：先用应用自带的那一份
    TargetPlatform.windows => const [
      CjkFontLoader.fontFamily,
      'Microsoft YaHei UI',
      EmojiFontLoader.fontFamily,
      'Segoe UI Emoji',
    ],
    TargetPlatform.macOS => const ['PingFang SC', 'Apple Color Emoji'],
    _ => const ['Noto Sans CJK SC', 'Noto Color Emoji'],
  };

  /// 繁体界面用的那一份：汉字换成同一家族的繁体字体（字形按繁体的写法），emoji 和 [fontFallback] 一样。
  /// Windows 上不用 CsSansSC：它的字形是简体的写法，繁简共用的字会画成大陆字形。
  static List<String> traditionalFontFallback([TargetPlatform? platform]) => switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.windows => const ['Microsoft JhengHei UI', EmojiFontLoader.fontFamily, 'Segoe UI Emoji'],
    TargetPlatform.macOS => const ['PingFang TC', 'Apple Color Emoji'],
    _ => const ['Noto Sans CJK TC', 'Noto Color Emoji'],
  };

  /// 这个界面语言的汉字是不是繁体：写明 Hant 的；没有写字形、地区是台港澳的。
  static bool usesTraditionalHan(Locale locale) {
    if (locale.languageCode != 'zh') return false;
    if (locale.scriptCode != null) return locale.scriptCode == 'Hant';
    return const {'TW', 'HK', 'MO'}.contains(locale.countryCode);
  }

  /// 内容面靠侧栏的上角的圆角。
  static const double sheetRadius = 14;

  /// 内容面：浅色接近白，深色是提亮一点的底色。连没连上由窗口的外框说（见 [WindowFrame]）。
  static Color sheet(AppTone tone, Brightness brightness) => Color.alphaBlend(
    const Color(0xFFFFFFFF).withValues(alpha: brightness == Brightness.dark ? 0.04 : 0.92),
    tone.page,
  );

  /// 内容面靠侧栏和顶条的一圈细线：两边底色很接近时（深色、已连接）也看得出面从哪里开始。
  static BorderSide sheetLine(AppTone tone) =>
      BorderSide(color: tone.ink.withValues(alpha: _dark(tone) ? 0.12 : 0.08));

  /// 鼠标停着的行、平按钮的底：[fill] 淡一档。
  static Color hover(AppTone tone) => fill(tone).withValues(alpha: _dark(tone) ? 0.6 : 0.5);

  /// 列表里选中的行：[fill]，上面的名字是深蓝的粗体。
  /// 浅色不用再深一档的栏色：已连接的浅色下，行里的小字（类型、延迟）压在栏色上不到 4.5:1。
  /// 实心的深蓝只留给侧栏的当前页、分段选择、开着的开关。
  static Color selectedFill(AppTone tone) => fill(tone);

  /// 画在内容面上的填充（选中的行、输入框、搜索框、读数的胶囊）。
  /// 浅色用面板色。深色的内容面是页面色提亮一点，正好落在面板色上，两者分不开：
  /// 深色改用再亮一档的栏色。
  static Color fill(AppTone tone) => _dark(tone) ? tone.bar : tone.card;

  /// 设置页一组的卡片底色：比内容面深一点（深色是亮一点），又比卡片里的输入框（[fill]）淡，
  /// 三样一层一层分得开。没有阴影，靠这一点底色分出一组。
  static Color group(AppTone tone) {
    final dark = _dark(tone);
    final sheet = DesktopLook.sheet(tone, dark ? Brightness.dark : Brightness.light);
    return dark
        ? Color.alphaBlend(const Color(0xFFFFFFFF).withValues(alpha: 0.035), sheet)
        : Color.alphaBlend(tone.card.withValues(alpha: 0.4), sheet);
  }

  /// 状态带上的小字：正文色淡一档。带的底比内容面深，灰字压在上面对比度不够稳。
  static Color onBand(AppTone tone) => tone.ink.withValues(alpha: 0.74);

  /// 弹出来的面（对话框、确认框、菜单）外面的一圈细边。
  ///
  /// 深色下这些面和后面被压暗的界面几乎同色，阴影在深色的底上也看不出：靠这一圈分开。
  /// 浅色下面比后面亮得多，不要边。
  static BorderSide edge(AppTone tone) => _dark(tone) ? BorderSide(color: tone.track) : BorderSide.none;

  static bool _dark(AppTone tone) => tone.page.computeLuminance() < 0.2;
}

import 'package:clash_sing_app/src/common/cjk_font_loader.dart';
import 'package:clash_sing_app/src/common/emoji_font_loader.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart' show WindowFrame;
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 鼠标操作的平台上的「表达」：字体、表面、控件的画法。
///
/// 品牌（深蓝表示选中、底色跟着连接状态换、能按的东西是胶囊、信息的主次）所有平台一样；
/// 这里只定桌面怎么把它画出来。颜色都从 [AppTone] 的角色算出来，不另起一套色值。
abstract final class DesktopLook {
  /// 内容面里的东西到左右两边：框、底色块、按钮在 [blockEdge]；块里的字再缩进 [textIndent]。
  /// 不在块里的字（页标题、说明、表头）直接从 [textEdge] 起，所以一页的字都在一条竖线上。
  static const double blockEdge = 14;
  static const double textIndent = 10;
  static const double textEdge = blockEdge + textIndent;

  /// 对话框四边留多少：标题、标签、输入框、文字按钮的字都从这里起，右下角的键也到这里。
  static const double dialogInset = 24;

  /// 对话框的标题。
  static TextStyle dialogTitle(AppTone tone) =>
      TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w700, color: tone.ink);

  /// 输入框和搜索框里的字：填好的用正文色，占位用次要色，字号、字重、字距一样（不写字距的话
  /// 跟着主题的正文多出半个像素）。
  static TextStyle fieldText(AppTone tone) => _field.copyWith(color: tone.ink);
  static TextStyle fieldHint(AppTone tone) => _field.copyWith(color: tone.mut);
  static const TextStyle _field = TextStyle(fontSize: 13, fontWeight: FontWeight.w400, letterSpacing: 0);

  /// 开关（设置里的、侧栏的连接开关）的轨道。
  static const double toggleWidth = 46;
  static const double toggleHeight = 26;
  static const Size toggle = Size(toggleWidth, toggleHeight);

  /// 主页里的节点（连同左右的边）比这宽时排成多列，不够宽时是一张表。
  static const double tableMaxWidth = 880;

  /// 表（节点、订阅、规则）铺满窗口，左右的边一样宽。窗口很宽时多出来的几列按比例分，不全给第一列：
  /// 名字和它后面的数字不隔着整个屏幕。
  ///
  /// 一列分到多少：[width] 是表多宽（按默认字号折算），[share] 是这一列占多出来的几成。
  /// 名字、规则内容不用它，占剩下的，分得最多。
  static double extraColumn(double width, double share) => math.max(0.0, width - 1000) * share;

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
      BorderSide(color: tone.ink.withValues(alpha: _dark(tone) ? 0.2 : 0.08));

  /// 鼠标停着的行、平按钮的底：[fill] 淡一档。
  static Color hover(AppTone tone) => fill(tone).withValues(alpha: _dark(tone) ? 0.6 : 0.5);

  /// 列表里选中的行：[fill]，上面的名字是深蓝的粗体。
  /// 浅色不用再深一档的栏色：行里的小字（类型、延迟）压在上面刚过 4.5:1。
  /// 实心的深蓝只留给分段选择、开着的开关。
  static Color selectedFill(AppTone tone) => fill(tone);

  /// 画在内容面上的填充（选中的行、输入框、搜索框、读数的胶囊）。
  /// 浅色用面板色。深色的内容面是页面色提亮一点，正好落在面板色上，两者分不开：
  /// 深色改用再亮一档的栏色。
  static Color fill(AppTone tone) => _dark(tone) ? tone.bar : tone.card;

  /// 输入框和下拉框外面的一圈 1 宽的线：[fill] 和内容面只差一点，靠它看得出哪里能填。
  /// 对框里框外的底色都在 3:1 以上。
  static Color fieldLine(AppTone tone) => _dark(tone) ? const Color(0xFF747B88) : const Color(0xFF7D848F);

  /// 现在不能点的按钮的底，上面的字用次要色。比 [fill] 淡：不然和次要按钮（[fill] 的底、正文色的字）
  /// 只差字的深浅，看不出不能点。
  static Color disabledFill(AppTone tone) => hover(tone);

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

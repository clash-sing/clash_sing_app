import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:material_ui/material_ui.dart';

/// 界面的一组色调。明暗各一套，未连接和已连接各一套，一共四组；鼠标操作的平台连上时另有两组。
///
/// 规则：没连是带一点蓝的灰，连上是品牌蓝（深色模式连上是墨蓝）。
/// 页面底色、面板、底部栏一起换；根部按连接状态切换并渐变（见 main.dart）。
/// 鼠标操作的平台上连没连上由窗口的外框说（见 [WindowFrame]），内容面连上时只带很淡的蓝。
/// 页面只经这里取色，不直接写色值。
///
/// 品牌色：深蓝 #051A48 是浅色的选中（图标和启动画面是 #041A48），[brand] 是连接用的蓝（电视导入网页的按钮也用它）。
/// 底色和灰都带同一个色相的蓝，不偏紫；红、琥珀、绿只表示状态。见 test/theme/brand_hue_test.dart。
class AppTone extends ThemeExtension<AppTone> {
  const AppTone({
    required this.page,
    required this.card,
    required this.bar,
    required this.ink,
    required this.mut,
    required this.sel,
    required this.onSel,
    required this.track,
    required this.power,
    required this.onPower,
    required this.powerRing,
    required this.dot,
    required this.bad,
    required this.scrim,
    required this.shadow,
    required this.fast,
    required this.medium,
    required this.slow,
    required this.fastOnSel,
    required this.mediumOnSel,
    required this.slowOnSel,
  });

  /// 品牌蓝：电源键、「已连接」、网速曲线。底色深的时候用同一色相里亮一些的：深色主题的
  /// 内容面上是 #599AFF，桌面深蓝外框上的连接开关是 #2F7BF0。
  static const brand = Color(0xFF1766E3);

  /// 页面底色。
  final Color page;

  /// 面板（拼块）的底色。
  final Color card;

  /// 底部栏的底色。
  final Color bar;

  /// 文字 / 次要文字。
  final Color ink;
  final Color mut;

  /// 「选中」的底色和它上面的文字色。全 App 的选中只有这一种样子。
  final Color sel;
  final Color onSel;

  /// 轨道、分隔线这类很淡的线。
  final Color track;

  /// 电源键的填充、图标、描边。
  final Color power;
  final Color onPower;
  final Color powerRing;

  /// 页头状态圆点。
  final Color dot;

  /// 出错、报警、删除。
  final Color bad;

  /// 底部面板背后的遮罩。
  final Color scrim;

  /// 阴影的颜色（不透明）。各处按自己要的深浅调透明度。
  /// 浅色带一点品牌的深蓝；深色用黑：深蓝比深色的页面底色还亮，画出来是一层发灰的光，不是压暗。
  final Color shadow;

  /// 延迟数字的三档；`OnSel` 是压在「选中」底色上时用的那一组。
  final Color fast;
  final Color medium;
  final Color slow;
  final Color fastOnSel;
  final Color mediumOnSel;
  final Color slowOnSel;

  /// 当前的一组色调。主题里没有挂它时（例如测试里没指定主题），按明暗取未连接的那一组。
  static AppTone of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppTone>() ?? resolve(theme.brightness, connected: false);
  }

  /// 取一组色调。[desktop]：鼠标操作的平台上连上以后的那一组，不给就看现在是什么平台。
  static AppTone resolve(Brightness brightness, {required bool connected, bool? desktop}) {
    final dark = brightness == Brightness.dark;
    if (!connected) return dark ? _darkOff : _lightOff;
    if (desktop ?? isDesktopPlatform) return dark ? _deskDarkOn : _deskLightOn;
    return dark ? _darkOn : _lightOn;
  }

  static const _lightOff = AppTone(
    page: Color(0xFFF4F6FA),
    card: Color(0xFFE6EBF2),
    bar: Color(0xFFDDE3EC),
    ink: Color(0xFF181C23),
    mut: Color(0xFF585F6B),
    sel: Color(0xFF051A48),
    onSel: Color(0xFFFFFFFF),
    track: Color(0x21181C23),
    power: Color(0xFFFFFFFF),
    onPower: Color(0xFF051A48),
    powerRing: Color(0xFF051A48),
    dot: Color(0xFF979DA8),
    bad: Color(0xFFC5221F),
    scrim: Color(0x6B070F1E),
    shadow: Color(0xFF051A48),
    fast: Color(0xFF176F35),
    medium: Color(0xFF955400),
    slow: Color(0xFFBA1A1A),
    fastOnSel: Color(0xFF7FE39F),
    mediumOnSel: Color(0xFFFFC46B),
    slowOnSel: Color(0xFFFFB4AB),
  );

  // 页面、面板、栏比未连接那一组深一档、带蓝：单看一张图也分得出连没连上。
  // 面板深了以后，压在它上面的红字和琥珀字跟着深一点，对比度才不低于 4.5:1。
  static const _lightOn = AppTone(
    page: Color(0xFFE1EDFF),
    card: Color(0xFFCEE1FE),
    bar: Color(0xFFB7D3FE),
    ink: Color(0xFF181C23),
    mut: Color(0xFF585F6B),
    sel: Color(0xFF051A48),
    onSel: Color(0xFFFFFFFF),
    track: Color(0x24051A48),
    power: brand,
    onPower: Color(0xFFFFFFFF),
    powerRing: brand,
    dot: brand,
    bad: Color(0xFFBC201D),
    scrim: Color(0x6B070F1E),
    shadow: Color(0xFF051A48),
    fast: Color(0xFF176F35),
    medium: Color(0xFF8F5100),
    slow: Color(0xFFBA1A1A),
    fastOnSel: Color(0xFF7FE39F),
    mediumOnSel: Color(0xFFFFC46B),
    slowOnSel: Color(0xFFFFB4AB),
  );

  static const _darkOff = AppTone(
    page: Color(0xFF0F131A),
    card: Color(0xFF191F2A),
    bar: Color(0xFF262D3A),
    ink: Color(0xFFE2E5EA),
    mut: Color(0xFFA0A7B3),
    // 深色的选中色比电源键的环（#A4C5FE）暗一档：整块铺开时（选中的节点、订阅、
    // 底部栏的胶囊）不在暗背景上发亮刺眼。选中底色上的字和延迟三色跟着压深，
    // 对比度见 test/theme/app_tone_contrast_test.dart
    sel: Color(0xFF8EB7F8),
    onSel: Color(0xFF081C45),
    track: Color(0x26FFFFFF),
    power: Color(0xFF0F131A),
    onPower: Color(0xFFA4C5FE),
    powerRing: Color(0xFFA4C5FE),
    dot: Color(0xFF696F7A),
    bad: Color(0xFFFFB4AB),
    scrim: Color(0x99000000),
    shadow: Color(0xFF000000),
    fast: Color(0xFF7FE39F),
    medium: Color(0xFFFFC46B),
    slow: Color(0xFFFFB4AB),
    fastOnSel: Color(0xFF094520),
    mediumOnSel: Color(0xFF5A3100),
    slowOnSel: Color(0xFF7A0A0A),
  );

  static const _darkOn = AppTone(
    page: Color(0xFF040E27),
    card: Color(0xFF0B1C45),
    bar: Color(0xFF142E6B),
    ink: Color(0xFFE2E5EA),
    mut: Color(0xFFA0A7B3),
    sel: Color(0xFF8EB7F8),
    onSel: Color(0xFF081C45),
    track: Color(0x26FFFFFF),
    power: Color(0xFF599AFF),
    onPower: Color(0xFF03133A),
    powerRing: Color(0xFF599AFF),
    dot: Color(0xFF599AFF),
    bad: Color(0xFFFFB4AB),
    scrim: Color(0x99000000),
    shadow: Color(0xFF000000),
    fast: Color(0xFF7FE39F),
    medium: Color(0xFFFFC46B),
    slow: Color(0xFFFFB4AB),
    fastOnSel: Color(0xFF094520),
    mediumOnSel: Color(0xFF5A3100),
    slowOnSel: Color(0xFF7A0A0A),
  );

  // 鼠标操作的平台：外框已经是深蓝，内容面比手机的浅（深色主题里比手机的深），两块拉得开
  static const _deskLightOn = AppTone(
    page: Color(0xFFEFF5FF),
    card: Color(0xFFDBE9FF),
    bar: Color(0xFFC8DDFF),
    ink: Color(0xFF181C23),
    mut: Color(0xFF585F6B),
    sel: Color(0xFF051A48),
    onSel: Color(0xFFFFFFFF),
    track: Color(0x24051A48),
    power: brand,
    onPower: Color(0xFFFFFFFF),
    powerRing: brand,
    dot: brand,
    bad: Color(0xFFBC201D),
    scrim: Color(0x6B070F1E),
    shadow: Color(0xFF051A48),
    fast: Color(0xFF176F35),
    medium: Color(0xFF8F5100),
    slow: Color(0xFFBA1A1A),
    fastOnSel: Color(0xFF7FE39F),
    mediumOnSel: Color(0xFFFFC46B),
    slowOnSel: Color(0xFFFFB4AB),
  );

  static const _deskDarkOn = AppTone(
    page: Color(0xFF030A1B),
    card: Color(0xFF071431),
    bar: Color(0xFF0E2552),
    ink: Color(0xFFE2E5EA),
    mut: Color(0xFFA0A7B3),
    sel: Color(0xFF8EB7F8),
    onSel: Color(0xFF081C45),
    track: Color(0x26FFFFFF),
    power: Color(0xFF599AFF),
    onPower: Color(0xFF03133A),
    powerRing: Color(0xFF599AFF),
    dot: Color(0xFF599AFF),
    bad: Color(0xFFFFB4AB),
    scrim: Color(0x99000000),
    shadow: Color(0xFF000000),
    fast: Color(0xFF7FE39F),
    medium: Color(0xFFFFC46B),
    slow: Color(0xFFFFB4AB),
    fastOnSel: Color(0xFF094520),
    mediumOnSel: Color(0xFF5A3100),
    slowOnSel: Color(0xFF7A0A0A),
  );

  /// 弹层（手机和平板的底部面板、更新弹窗）里用的那一组。深色主题里页面底色和压暗的页面几乎同色，
  /// 看不出弹层的边：底色换成底部栏那一档，里面的拼块再亮一档。浅色主题不变。
  AppTone sheet(Brightness brightness) => brightness == Brightness.light
      ? this
      : _with(page: bar, card: _lift(0.07), bar: _lift(0.14));

  /// 底部栏的底色往选中色靠 [t]。
  Color _lift(double t) => Color.lerp(bar, sel, t)!;

  AppTone _with({required Color page, required Color card, required Color bar}) => AppTone(
    page: page,
    card: card,
    bar: bar,
    ink: ink,
    mut: mut,
    sel: sel,
    onSel: onSel,
    track: track,
    power: power,
    onPower: onPower,
    powerRing: powerRing,
    dot: dot,
    bad: bad,
    scrim: scrim,
    shadow: shadow,
    fast: fast,
    medium: medium,
    slow: slow,
    fastOnSel: fastOnSel,
    mediumOnSel: mediumOnSel,
    slowOnSel: slowOnSel,
  );

  @override
  AppTone copyWith() => this;

  @override
  AppTone lerp(covariant ThemeExtension<AppTone>? other, double t) {
    if (other is! AppTone) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTone(
      page: c(page, other.page),
      card: c(card, other.card),
      bar: c(bar, other.bar),
      ink: c(ink, other.ink),
      mut: c(mut, other.mut),
      sel: c(sel, other.sel),
      onSel: c(onSel, other.onSel),
      track: c(track, other.track),
      power: c(power, other.power),
      onPower: c(onPower, other.onPower),
      powerRing: c(powerRing, other.powerRing),
      dot: c(dot, other.dot),
      bad: c(bad, other.bad),
      scrim: c(scrim, other.scrim),
      shadow: c(shadow, other.shadow),
      fast: c(fast, other.fast),
      medium: c(medium, other.medium),
      slow: c(slow, other.slow),
      fastOnSel: c(fastOnSel, other.fastOnSel),
      mediumOnSel: c(mediumOnSel, other.mediumOnSel),
      slowOnSel: c(slowOnSel, other.slowOnSel),
    );
  }
}

/// 动效用的曲线和时长。
abstract final class Motion {
  /// 滑动、展开、收起：平稳起步，减速到位，不回弹。来回用同一条。
  static const Curve slide = Cubic(0.2, 0, 0, 1);

  /// 铺开这类大动作的到达。
  static const Curve arrive = Cubic(0.16, 1, 0.3, 1);

  /// 离场：先慢后快。收起、退出用它；一上来就掉得很急会显得生硬。
  static const Curve depart = Cubic(0.3, 0, 0.8, 0.15);


  /// 鼠标操作的平台上过渡短一些：点一下马上就要看到结果，长的过渡在大窗口上显得慢。
  /// 前一个是手机、平板和电视的（毫秒），后一个是桌面的。
  static Duration _ms(int touch, int desktop) => Duration(milliseconds: isDesktopPlatform ? desktop : touch);

  static Duration get press => _ms(120, 100);

  /// 鼠标停上去、移开时底色出现和褪掉。
  static const Duration hover = Duration(milliseconds: 90);

  /// 转一圈、摆一下（更新中的图标、测速的图标、延迟数字变淡再回来）。
  static const Duration spin = Duration(milliseconds: 900);
  static Duration get fade => _ms(200, 120);

  /// 换到另一个页面。鼠标操作的平台上直接换，不用它。
  static const Duration page = Duration(milliseconds: 160);
  static Duration get select => _ms(320, 160);
  static Duration get tone => _ms(400, 200);

  /// 底色从电源键铺开、收回，和连接中的那一小圈。鼠标操作的平台另有画法（`WindowWash`），不用它们。
  static const Duration washIn = Duration(milliseconds: 620);
  static const Duration washOut = Duration(milliseconds: 320);
  static const Duration halo = Duration(milliseconds: 220);
  static Duration get unfold => _ms(420, 200);
  static Duration get fold => _ms(320, 160);
  static Duration get open => _ms(340, 180);
  static Duration get close => _ms(280, 140);
}

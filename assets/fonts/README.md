# 彩色 emoji 字体（仅 Windows 平台打包）

此目录存放 Noto Color Emoji 字体，用于修复 Windows 端 Flutter 不做 emoji
字体回退导致节点名 emoji 消失/国旗退化为字母的问题
（上游 [flutter/flutter#100964](https://github.com/flutter/flutter/issues/100964)）。

## 分发链路

pubspec.yaml 中以**平台条件 asset** 声明（`path: assets/fonts/` + `platforms: [windows]`），
仅进入 Windows 构建的 flutter_assets，Android APK 不受影响；
App 启动时由 `lib/src/common/emoji_font_loader.dart` 经
`FontLoader.addFont(rootBundle.load(...))` 运行时注册（`fonts:` 段不支持
`platforms` 条件，故不能静态注册），
主题侧（`lib/src/theme/app_theme.dart`）通过 `fontFamilyFallback` 引用，
注册必须在 `runApp` 之前 `await`（运行时注册不触发已渲染文本重排）。

## ⚠️ 注意

- 升级时**不要**把此字体移入 pubspec 的 `fonts:` 段做静态注册——
  那样会打进全平台构建产物（Android 每个分架构 APK +10 MB）；
- OFL 1.1 要求：LICENSE 随字体一同分发（已由 asset 目录声明覆盖）。
  本项目对 Noto Color Emoji 不做修改，文件名也保持原样。

## 文件清单

| 文件 | 说明 |
|------|------|
| `NotoColorEmoji.ttf` | 彩色 emoji 字体（CBDT 位图格式，含国旗字形） |
| `LICENSE-NotoColorEmoji.txt` | SIL Open Font License 1.1 原文 |

## 版本锚定

- 来源：https://github.com/googlefonts/noto-emoji
- 标签：`v2.051`（Unicode 17.0 update mk1，commit `8998f5d`）
- 下载地址：https://github.com/googlefonts/noto-emoji/raw/v2.051/fonts/NotoColorEmoji.ttf
- 大小：10,673,480 字节
- SHA-256：`72A635CB3D2F3524C51620CDDE406B217204E8A6A06C6A096FF8ED4B5FD6E27B`

## 升级方法

1. 到 [releases](https://github.com/googlefonts/noto-emoji/releases) 选择目标 tag，
   下载该 tag 下的 `fonts/NotoColorEmoji.ttf` 与 `fonts/LICENSE` 覆盖本目录；
2. 更新本 README 的版本锚定信息；
3. `flutter run -d windows` 验证代理页 emoji 彩色渲染（含国旗）。
4. 重新生成节点国旗的随包图片（见下一节）。

## 节点国旗的随包图片（`assets/flags/`，Windows 和 macOS 打包）

这份字体里的国旗是位图，只有 109 px 一档。Windows 上 emoji 走 DirectWrite 路径绘制，
位图缩到界面字号时按最近邻取样，国旗边缘出锯齿。所以单独画国旗的两处
（节点行最前面的国旗、主页当前节点的大旗）在 Windows 上改画图片：
`lib/src/ui/widgets/flag_badge.dart` 的 `FlagBadge` 按 `FilterQuality.medium` 缩小（解码时带 mipmap）。
占位和原来的那段字一样大。macOS 上也画这份图：系统字体里的旗同样字号下小一圈，
两个平台看起来不一样；占位按图的大小。没有对应图、或者在别的平台时照旧画字。夹在文字中间的国旗仍然是字。

- 来源：本目录的 `NotoColorEmoji.ttf`。每张图是字体 CBDT 表里一面旗的 PNG 数据，原样拷出，不重新编码；
  文件名是两个区域指示符对应的小写字母（`🇯🇵` → `jp.png`）。
- 不放图的旗：字体不认识、排成通用「未知旗」的组合；界面上不画的旗（`lib/src/utils/node_name.dart` 的 `_hiddenFlags`）。
- 有图的代码表在 `lib/src/ui/widgets/flag_image_codes.dart`，和图一起生成，不要手改；
  `test/ui/widgets/flag_images_test.dart` 检查两者一一对应。
- 许可证：`assets/flags/LICENSE.txt`。这些图按字体的衍生物处理，和字体一样用 OFL 1.1，文件开头写明来源。
- pubspec.yaml 里 `assets/flags/` 也是平台条件 asset，只给 windows 和 macos。

重新生成（升级字体后要做）：

```bash
# 依赖 Python 3.9+ 与 HarfBuzz 的 hb-shape（macOS：brew install harfbuzz；Debian / Ubuntu：apt install libharfbuzz-bin）
python3 scripts/extract_flag_images.py
```

脚本先删掉 `assets/flags/` 下原有的 PNG 再写，许可证文件不动；升级字体后把 `LICENSE.txt` 开头的版本号一起改掉。


---

# 手机端界面字体（全平台打包）

下面这些在 pubspec.yaml 的 `fonts:` 段静态注册，**所有平台**都会打进包里（和上面的 emoji 字体不同）。
都是从原字体裁剪出来的子集。它们的许可证文本另在 `assets:` 段逐个声明，全平台随包。

| 文件 | 来源 | 内容 | 许可证 |
|------|------|------|--------|
| `RobotoFlex-400/500/600/700/800.ttf` | Roboto Flex（Google Fonts） | 拉丁字符和数字 | `RobotoFlex-OFL.txt`（OFL 1.1） |
| `RobotoFlexWide-800.ttf` | Roboto Flex，宽度 112、字重 800 | 数字读数 | 同上 |
| `CsDisplayCjk.ttf` | Noto Sans SC 可变字体（Google Fonts `ofl/notosanssc`），字重轴取 750 | 9 个汉字：长期不限已到今天長 | `NotoSansSC-OFL.txt`（OFL 1.1） |
| `CsSymbols-Outline.ttf`、`CsSymbols-Filled.ttf` | Material Symbols Rounded | 41 个码位：`lib/src/theme/cs_icons.dart` 定义了其中 36 个（界面上实际用到 29 个，`doneAll`、`close`、`download`、`save`、`sortByAlpha`、`reorder`、`search` 这 7 个现在没有使用处）；另外 5 个（0xe162、0xe164、0xe8e9、0xe9b0、0xebb6）裁剪时带了进来，Dart 里没有引用 | `MaterialSymbols-LICENSE.txt`（Apache 2.0） |

## 重新裁剪 CsSymbols

码位清单从现有的字体里读，加上要新增的；两份用同一份清单。线宽、光学尺寸要和下面一致，否则旧图标会跟着变。

```python
# pip install fonttools
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

# https://github.com/google/material-design-icons/tree/master/variablefont （现在用的是 Version 2.978）
source = "MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf"
codepoints = [*TTFont("CsSymbols-Outline.ttf").getBestCmap(), 0xE14D]  # 换成要新增的码位
for fill, name in ((0, "CsSymbols-Outline.ttf"), (1, "CsSymbols-Filled.ttf")):
    font = TTFont(source)
    options = subset.Options()
    options.layout_features = []
    options.hinting = False
    options.name_IDs = [1, 2, 3, 4, 6]
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=codepoints)
    subsetter.subset(font)
    instancer.instantiateVariableFont(font, {"FILL": fill, "GRAD": 0, "opsz": 24, "wght": 500}).save(name)
```

## CsDisplayCjk 是什么

订阅读数里的大字位置有时是词（「长期」「不限」「已到期」「今天」）。回退表里的中文字体最粗只到粗体，
和旁边特粗的数字不一致，所以随包带这几个字。字重 750 是量出来的：汉字笔画多，
按「字框里被笔画占的比例」和数字对齐，比数字名义上的 800 低一档。

- 这是修改过的版本（裁剪、固定字重），按 OFL 的要求**改了名字**：Noto Sans SC 的许可证保留了
  字体名 `Source`，修改版不能沿用原名。字体内部的家族名是 `CsDisplayCjk`。
- 用到的字登记在 `lib/src/ui/widgets/mobile/readouts.dart` 的 `kDisplayCjkGlyphs`。
  改了那四个词的文案（`neverExpires`、`unlimitedData`、`expiredWord`、`todayWord`，简体和繁体），
  要重新裁剪并更新这个常量；`test/ui/main/shell_widgets_test.dart` 里有测试守着。

## 重新裁剪 CsDisplayCjk

```python
# pip install fonttools
from fontTools.ttLib import TTFont
from fontTools import subset
from fontTools.varLib import instancer

font = TTFont("NotoSansSC[wght].ttf")   # https://github.com/google/fonts/tree/main/ofl/notosanssc
options = subset.Options()
options.layout_features = []
options.hinting = False
options.name_IDs = [1, 2, 3, 4, 6, 13, 14]
subsetter = subset.Subsetter(options)
subsetter.populate(text="长期不限已到今天長")
subsetter.subset(font)
font = instancer.instantiateVariableFont(font, {"wght": 750})
for record in font["name"].names:
    if record.nameID in (1, 4, 16):
        record.string = "CsDisplayCjk"
    if record.nameID == 6:
        record.string = "CsDisplayCjk-Display"
font.save("CsDisplayCjk.ttf")
```


---

# Windows 中文字体 CsSansSC（仅 Windows 平台打包）

Windows 上汉字默认用系统的微软雅黑 UI。为了改善汉字的观感，这里随包带一份 Noto Sans SC 的子集
代替它，只换汉字的字形，不增加字重（常规和粗体两档）：`CjkFontLoader`（`lib/src/common/cjk_font_loader.dart`）在 `runApp`
之前用 `FontLoader` 注册，`DesktopLook.fontFallback` 把它排在微软雅黑前面。

- **只进 Windows 包**：两个文件直接放在本目录下，跟彩色 emoji 字体一样走 pubspec 里只给 Windows 的
  `path: assets/fonts/` 声明；理由也一样，不能移进 `fonts:` 段（那样 Android、macOS、Linux 的包都会
  多出约 4.9 MB）。macOS 用系统的苹方，不需要。
- **没带到的字落回微软雅黑**：子集外的字、或者注册失败时，回退表里的下一个就是
  `Microsoft YaHei UI`。两个文件有一个读不到就两档都不注册；文件读得到但数据损坏的情况不在
  加载时检查。子集外的字（简体界面里的繁体字、生僻字）由微软雅黑画，和相邻的字字形略有不同。
- **繁体界面不用它**：子集的字形是简体（大陆）的写法，繁简共用的字也会画成大陆字形，
  所以 `DesktopLook.traditionalFontFallback` 仍然直接用微软正黑体。
- **改了名字**：裁剪、固定字重后是修改版，按 OFL 的要求不能沿用带保留字体名（`Source`）的原名。
  字体内部的家族名是 `CsSansSC`，样式名 `Regular` / `Bold`；名字表只保留版权、版本和许可证三项原文，
  其余全部换掉或删去。许可证是同目录的 `NotoSansSC-OFL.txt`（全平台随包，见上一节）。

| 文件 | 字重（OS/2 usWeightClass） | 大小 | SHA-256 |
|------|------|------|------|
| `CsSansSC-400.ttf` | 400 | 2,412,544 字节 | `bac551d9a602bca778ed4a106561e90bd150a431597b39ffc3bcade6ffb95970` |
| `CsSansSC-700.ttf` | 700 | 2,413,120 字节 | `8359ae935f694a70a6f9747e465f20ead771d6bd4e3e585b540a1279142b2a23` |

两个文件合计 4,825,664 字节（安装后的体积）；安装包用 LZMA2 固实压缩，按 `xz -9e` 估算增加约 2.3 MB。

## 字符范围

共 7493 个码位，原字体里有字形的 7477 个（其余 16 个落回微软雅黑）。另外，fontTools 裁剪后的字符映射里
多出 U+220B（∋）、U+2245（≅）两个符号。

范围：

- GB2312 里除拉丁、希腊、西里尔字母以外的 7305 个字符：6763 个汉字，加 542 个符号（中文标点、
  全角字符、序号、假名、注音符号、制表符等）。GB2312 里的 48 个希腊字母、66 个西里尔字母和 26 个拼音带调
  字母不带：这次只换汉字的字形，这些字母用的字体和之前一样。希腊、西里尔字母仍由微软雅黑画，一个词里
  不会一半是这个字体、一半是那个字体；拼音带调字母照旧由 RobotoFlex 或微软雅黑画；
- CJK 符号和标点 U+3000–U+303F；
- 半角及全角形式 U+FF00–U+FFEF；
- `·—…‘’“”`。

界面文字和绝大多数简体节点名都在里面；不含 ASCII（拉丁字母和数字用 RobotoFlex）。

## 版本锚定

- 来源：https://github.com/google/fonts 的 `ofl/notosanssc/NotoSansSC[wght].ttf`（Noto Sans SC 2.004，可变字体）
- 提交：`2894aab31764f10f29c421bdfd2340d3b382d384`（Noto Sans SC hotfix2）
- 下载地址：https://github.com/google/fonts/raw/2894aab31764f10f29c421bdfd2340d3b382d384/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf
- 大小：17,772,300 字节
- SHA-256：`a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da`

## 重新裁剪 CsSansSC

用同一个原字体和同一版 fontTools 跑下面的脚本，得到的两个文件和上表的 SHA-256 一致
（脚本保留了原字体的时间戳）。约需十几秒。

```python
# pip install fonttools==4.69.1
# python build_cs_sans_sc.py "NotoSansSC[wght].ttf"   → CsSansSC-400.ttf、CsSansSC-700.ttf
import sys
import unicodedata
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer


def gb2312():
    chars = set()
    for hi in range(0xA1, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    return chars


chars = (
    gb2312()
    | {chr(c) for c in range(0x3000, 0x3040)}  # CJK 符号和标点
    | {chr(c) for c in range(0xFF00, 0xFFF0)}  # 半角及全角形式
    | set("·—…‘’“”")
)
# 只换汉字的字形：GB2312 里的希腊、西里尔字母和拼音带调字母不带，用的字体和之前一样；
# 希腊、西里尔字母仍由微软雅黑画，否则一个词里带进来的字母和没带进来的字母（如乌克兰文的 ї）会是两种字体
chars = {c for c in chars if unicodedata.name(c, "").split(" ")[0] not in ("LATIN", "GREEK", "CYRILLIC")}
assert len(chars) == 7493

for weight, style in ((400, "Regular"), (700, "Bold")):
    font = instancer.instantiateVariableFont(TTFont(sys.argv[1]), {"wght": weight})
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.hinting = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=[ord(c) for c in chars])
    subsetter.subset(font)
    # 修改版不能沿用原名（OFL 保留字体名 'Source'）：只留版权、版本、许可证，名字全部换掉
    name = font["name"]
    for record in list(name.names):
        if record.nameID not in (0, 5, 13, 14):
            name.removeNames(nameID=record.nameID)
    for name_id, value in (
        (1, "CsSansSC"),
        (2, style),
        (3, f"CsSansSC-{style}"),
        (4, f"CsSansSC {style}"),
        (6, f"CsSansSC-{style}"),
    ):
        name.setName(value, name_id, 3, 1, 0x409)
    del font["STAT"]  # 静态字体用不到，它引用的名字也已删掉
    os2 = font["OS/2"]
    os2.fsSelection = (os2.fsSelection & ~0b1100001) | (0b100000 if weight == 700 else 0b1000000)
    font["head"].macStyle = 1 if weight == 700 else 0
    font.recalcTimestamp = False  # 保留原字体的时间戳，重新裁剪得到同样的文件
    font.save(f"CsSansSC-{weight}.ttf")
```

升级时：换掉原字体，更新上面的版本锚定、文件表和字符数，再用 `flutter run -d windows` 看一遍
常规和粗体的汉字（设置页标题、节点名）。

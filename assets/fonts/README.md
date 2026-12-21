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

## 节点国旗的随包图片（`assets/flags/`，仅 Windows 平台打包）

这份字体里的国旗是位图，只有 109 px 一档。Windows 上 emoji 走 DirectWrite 路径绘制，
位图缩到界面字号时按最近邻取样，国旗边缘出锯齿。所以单独画国旗的两处
（节点行最前面的国旗、主页当前节点的大旗）在 Windows 上改画图片：
`lib/src/ui/widgets/flag_badge.dart` 的 `FlagBadge` 按 `FilterQuality.medium` 缩小（解码时带 mipmap）。
占位和原来的那段字一样大；没有对应图、或者不是 Windows 时照旧画字。夹在文字中间的国旗仍然是字。

- 来源：本目录的 `NotoColorEmoji.ttf`。每张图是字体 CBDT 表里一面旗的 PNG 数据，原样拷出，不重新编码；
  文件名是两个区域指示符对应的小写字母（`🇯🇵` → `jp.png`）。
- 不放图的旗：字体不认识、排成通用「未知旗」的组合；界面上不画的旗（`lib/src/utils/node_name.dart` 的 `_hiddenFlags`）。
- 有图的代码表在 `lib/src/ui/widgets/flag_image_codes.dart`，和图一起生成，不要手改；
  `test/ui/widgets/flag_images_test.dart` 检查两者一一对应。
- 许可证：`assets/flags/LICENSE.txt`。这些图按字体的衍生物处理，和字体一样用 OFL 1.1，文件开头写明来源。
- pubspec.yaml 里 `assets/flags/` 也是平台条件 asset，只给 windows。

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
| `CsSymbols-Outline.ttf`、`CsSymbols-Filled.ttf` | Material Symbols Rounded | 40 个码位：`lib/src/theme/cs_icons.dart` 定义了其中 35 个（界面上实际用到 28 个，`doneAll`、`close`、`download`、`save`、`sortByAlpha`、`reorder`、`search` 这 7 个现在没有使用处）；另外 5 个（0xe162、0xe164、0xe8e9、0xe9b0、0xebb6）裁剪时带了进来，Dart 里没有引用 | `MaterialSymbols-LICENSE.txt`（Apache 2.0） |

## CsDisplayCjk 是什么

订阅读数里的大字位置有时是词（「长期」「不限」「已到期」「今天」）。系统中文字体最粗只到粗体，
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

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
- OFL 1.1 要求：LICENSE 随字体一同分发（已由 asset 目录声明覆盖）、
  不得修改或重命名字体文件本体。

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

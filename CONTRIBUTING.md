# Contributing to Clash Sing

[中文说明](#参与贡献)

Thanks for helping. This file explains where to ask, how to report problems, and how to send a pull request.

## Questions

Ask in the Telegram group [@clash_sing](https://t.me/clash_sing). New versions and announcements are posted in the Telegram channel [@clashsing](https://t.me/clashsing).

## Bugs and feature requests

Open an [issue](https://github.com/clash-sing/clash_sing_app/issues) with the bug report or feature request form. Do not paste your subscription link, and mask node addresses, tokens, and local paths in logs and screenshots.

Security vulnerabilities: do not describe them in an issue; see [SECURITY.md](SECURITY.md) for how to report.

## Pull requests

For a large change, please open an issue first so we can agree on the approach before you write the code.

1. Fork the repository and create your branch from `develop`. Open the pull request against `develop`, not `main`.
2. Use Flutter on the stable channel (the Dart SDK version is set in `pubspec.yaml`), then run:
   - `flutter pub get`
   - `dart run build_runner build` if you changed `@JsonSerializable` models or drift table definitions; commit the generated `*.g.dart` files.
   - `flutter gen-l10n` if you changed `lib/l10n/*.arb`; commit `lib/generated/`.
   - `flutter analyze` (no new issues) and `flutter test` (all pass).
3. Do not commit an enabled `dependency_overrides` section in `pubspec.yaml`.
4. Fill in the pull request template: what changed and why, and how you tested it (platform, version, what you did, what you saw). Add before and after screenshots for UI changes.

Translations: `lib/l10n/app_zh.arb` is the template; `app_en.arb` and `app_zh_Hant.arb` follow it. Add a new string to all three files.

The sing-box core wrapper and the Android VPN service live in [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box); the Windows background service lives in [clash_sing_service](https://github.com/clash-sing/clash_sing_service). Send changes to those parts to those repositories.

## License

Clash Sing is licensed under [GPL-3.0](LICENSE). By submitting a pull request, you agree that your contribution is licensed under the same license.

---

## 参与贡献

**提问**：到 Telegram 群 [@clash_sing](https://t.me/clash_sing)。新版本与公告发在 Telegram 频道 [@clashsing](https://t.me/clashsing)。

**Bug 与功能建议**：在 [Issues](https://github.com/clash-sing/clash_sing_app/issues) 用「Bug 报告」或「功能建议」表单提交。不要贴订阅链接；日志和截图里的节点地址、token、本机路径先遮掉。不要在 issue 里写安全漏洞，怎么报告见 [SECURITY.md](SECURITY.md)。

**提交 PR**：大改动请先开 issue 商量做法，再写代码。

1. Fork 仓库，从 `develop` 拉分支；PR 提到 `develop`，不要提到 `main`。
2. 用 stable 渠道的 Flutter（Dart SDK 版本见 `pubspec.yaml`），然后运行：
   - `flutter pub get`
   - 改了 `@JsonSerializable` 模型或 drift 表定义的，运行 `dart run build_runner build`，生成的 `*.g.dart` 一起提交；
   - 改了 `lib/l10n/*.arb` 的，运行 `flutter gen-l10n`，`lib/generated/` 一起提交；
   - `flutter analyze` 没有新增问题，`flutter test` 全部通过。
3. 不要提交启用状态的 `pubspec.yaml` `dependency_overrides` 段。
4. 按 PR 模板写清改了什么、为什么改、怎么验证的（平台、版本、做了什么、看到什么）；界面改动附改前改后的截图。

**翻译**：`lib/l10n/app_zh.arb` 是模板，`app_en.arb`、`app_zh_Hant.arb` 跟着它。新加的文字三个文件都要加。

**其他仓库**：内核封装和安卓 VPN 服务在 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box)，Windows 后台服务在 [clash_sing_service](https://github.com/clash-sing/clash_sing_service)，这两部分的改动请提到对应仓库。

**许可证**：Clash Sing 按 [GPL-3.0](LICENSE) 授权。提交 PR 即表示你同意你的贡献按同一许可证授权。

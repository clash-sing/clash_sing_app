# Security Policy

[中文说明](#安全政策)

## Supported Versions

Only the latest Clash Sing release, including the Windows background service it ships with, receives security fixes. Older releases are not patched.

| Version | Supported |
| :-- | :-- |
| Latest release | Yes |
| Older releases | No |

Before you report, please check whether the problem still happens on the latest release.

## Reporting a Vulnerability

Report vulnerabilities privately through GitHub's private vulnerability reporting. This is the only private reporting channel.

1. Open the repository where the problem is:
   - [clash_sing_app](https://github.com/clash-sing/clash_sing_app): the Clash Sing app
   - [clash_sing_service](https://github.com/clash-sing/clash_sing_service): the Windows background service
   - [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box): the core wrapper, including the Android VPN service
2. Go to the **Security** tab, open **Advisories**, and click **Report a vulnerability**.
3. Describe the problem: the affected version and platform, the steps to reproduce it, and what an attacker could do with it.

Do not include your subscription link, real node addresses, or other credentials in the report.

**Do not post vulnerability details in public issues.** If you do not see the **Report a vulnerability** button, private reporting is not turned on yet. Do not put the details in a public issue in the meantime; instead, open an issue in [clash_sing_app](https://github.com/clash-sing/clash_sing_app/issues) with the **Feature request** form, title it "Please turn on private vulnerability reporting", and write only that sentence in the required fields, with nothing about the problem itself.

Problems in the sing-box core itself belong upstream: report them to [SagerNet/sing-box](https://github.com/SagerNet/sing-box). If you are not sure whether the problem is in the core, report it to us as described above.

## What to Expect

- We do not promise a response time.
- When a fix is made, it ships in a new release. Older releases do not get fixes.

---

## 安全政策

**支持的版本**：只修最新的 Clash Sing 版本（含它带的 Windows 后台服务），旧版本不补修。报告前请先确认问题在最新版本上还在。

**怎么报告**：只通过 GitHub 的漏洞私下报告功能（private vulnerability reporting）报告，这是唯一的私下渠道。打开出问题的仓库（App 是 [clash_sing_app](https://github.com/clash-sing/clash_sing_app)，Windows 后台服务是 [clash_sing_service](https://github.com/clash-sing/clash_sing_service)，内核封装（含安卓 VPN 服务）是 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box)），进入 **Security** 标签页，打开 **Advisories**，点 **Report a vulnerability**。写明受影响的版本与平台、复现步骤、攻击者能用它做什么。不要附上订阅链接、真实节点地址或其他凭据。

**不要在公开 issue 里贴漏洞细节。** 看不到 **Report a vulnerability** 按钮，说明私下报告功能还没开。这时也不要把细节发到公开 issue；请到 [clash_sing_app](https://github.com/clash-sing/clash_sing_app/issues) 用「功能建议」表单开一个 issue，标题写「请开启私下漏洞报告」，必填栏只写这一句，不写问题本身。

sing-box 内核本身的问题请报给上游 [SagerNet/sing-box](https://github.com/SagerNet/sing-box)；不确定是不是内核的问题，按上面的方式报给我们。

**之后会怎样**：不承诺响应时限。修好的问题随新版本发布，旧版本不补修。

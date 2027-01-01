# Clash Sing

[中文](README.md) | English

An open-source proxy client built on the sing-box core. Paste a subscription link (Clash, sing-box, or V2Ray), connect with one tap, and switch nodes any time.

- One app for Android phones, tablets, Android TV and TV boxes, no separate TV version; Android 8.0 or later
- A separate installer for Windows 10 and 11; choose proxy or direct for individual programs (with "System proxy", this only affects programs that use the system proxy)
- No account, no sign-in

[![Release](https://img.shields.io/github/v/release/clash-sing/clash_sing_app)](https://github.com/clash-sing/clash_sing_app/releases/latest)
[![License](https://img.shields.io/github/license/clash-sing/clash_sing_app)](LICENSE)
[![Telegram](https://img.shields.io/badge/Telegram-group-2CA5E0?logo=telegram)](https://t.me/clash_sing)

**[Download the latest release →](https://github.com/clash-sing/clash_sing_app/releases/latest)** (which file to pick: [Download and install](#download-and-install)) · Website: [clashsing.com](https://clashsing.com)

Like it? Give it a ⭐ Star to help others find it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/devices-en-dark.webp">
  <img src="docs/screenshots/devices-en-light.webp" alt="Clash Sing 2.5.0 home screens, all connected: Windows, Android phone, TV, tablet">
</picture>

| Device | Requires | Download | Guide |
| :-- | :-- | :-- | :-- |
| Windows PC | Windows 10 or 11 (ARM PCs need Windows 11) | [Download](https://github.com/clash-sing/clash_sing_app/releases/latest) | [Installation steps](https://clashsing.com/en/docs/download/?os=windows#steps-windows) |
| Android phone, tablet, TV | Android 8.0 or later | [Download](https://github.com/clash-sing/clash_sing_app/releases/latest) | [Android guide](https://clashsing.com/en/docs/android/) |

## What it does

- **Import subscriptions**: subscription links in three formats: Clash (YAML), sing-box (JSON), and V2Ray share links (a list of links in standard Base64, padded with `=` to a multiple of 4; the URL-safe variant and Base64 without padding are not supported; vless, vmess, trojan, ss, hysteria2 (including hy2), hysteria, tuic (v5), and anytls are supported). Clash and V2Ray subscriptions are converted to a sing-box config on import (routing uses the app's default rules rather than the rules in a Clash subscription); individual nodes that are misconfigured or not supported by the core are skipped automatically; on Android phones, tablets, and Windows, the reasons are listed on the subscription entry. A single share link (such as `vless://…`) cannot be imported directly. On Android phones, tablets, and Windows you can also import a local file (json, yaml, yml, or txt); on Android TV you can scan a QR code on the "Add from phone" page to send a subscription link from a phone on the same local network.
- **One-tap connect**: accept the system permission prompts (on first connect on Android, on first launch on Windows; on Windows, again when you connect after an upgrade if the background service needs updating); once connected, traffic goes through the node or direct, according to the selected mode. On Windows you can choose the proxy mode: "Tun mode" handles traffic from the whole computer; "System proxy" only covers programs that follow the system setting, such as browsers.
- **Switch nodes**: change the node on the home screen (tablets and Windows list nodes directly on the home screen); traffic moves to the new node right away.
- **Custom rules**: on Android phones, tablets, and Windows, add global or per-subscription routing rules (matching domain, domain suffix, keyword, or regex, IP CIDR, or port; also Android package name on Android, and process name or path on Windows) to send traffic direct, block it, or route it through a proxy; per-subscription rules can also target a specific proxy group in that subscription. If you are connected when you add one, choose "Reconnect" to apply it.
- **Disconnect cleanly**: on disconnect, the app removes the virtual network interface and the device goes back to a direct connection; with "System proxy" on Windows, it restores the system proxy settings you had before connecting.
- **Recovers after network changes**: after switching between Wi-Fi and mobile data, or turning airplane mode on and off, the connection comes back and traffic goes through the node again.

## Download and install

Get the installers from the [Releases page](https://github.com/clash-sing/clash_sing_app/releases/latest). Each release includes:

| File | For |
| :-- | :-- |
| `ClashSing-Android-<version>-arm64-v8a.apk` | Recommended. Most 64-bit Android phones and tablets |
| `ClashSing-Android-<version>-armeabi-v7a.apk` | 32-bit Android devices |
| `ClashSing-Android-<version>-x86_64.apk` | x86_64 Android devices, such as Android emulators on a PC |
| `ClashSing-Android-<version>-universal.apk` | Contains arm64-v8a and x86_64; largest file. 32-bit devices need the armeabi-v7a build |
| `ClashSing-Windows-<version>-x64.exe` | Windows installer; see each release's notes for features and fixes |

No installers for macOS, Linux, or iOS yet.

- **Requirements**: Android 8.0 or later; Windows 10 or 11 on x64, or Windows 11 on arm64; macOS 13 or later (no installer yet).
- **Android tablets**: use an Android APK from the table above (the same installer as for phones). Large screens use sidebar navigation, list nodes directly on the home screen, and show Home, Subscriptions, and Settings in two columns in landscape.
- **Android TV and TV boxes**: use an Android APK from the table above (the same installer as for phones). When the app detects a TV device, it switches automatically to the TV interface built for a remote control.
- **Windows 11 on arm64**: install the x64 installer; the app itself runs under x64 emulation, while the core and the system service run natively on arm64.
- **Windows blocks the download or the installer**: the Windows installer is not code-signed, so Microsoft Defender SmartScreen may stop you twice. If Edge says the file "isn't commonly downloaded", open the **…** menu on that download and choose **Keep**, then click the arrow next to **Delete** and choose **Keep anyway**. Once it is downloaded, check its SHA256 as described in [Verify your download](#verify-your-download). If it matches, run it; when "Windows protected your PC" appears, click **More info**, then **Run anyway**. If it does not match, do not run it; download it again from the Releases page above.
- **Upgrading**: on Android, tap "Update" in the "Update available" dialog; the app downloads the installer and opens the system's install screen, and the first time you need to allow Clash Sing to install apps. On Windows, tap "Update" as well and choose **Yes** in the administrator prompt; the app closes and reopens by itself when the installation finishes. In v2.4.0 and earlier: download the new version and install it over the old one. Your subscriptions and rules stay; the VPN may disconnect during installation.

## Verify your download

Starting with v2.3.0, each release includes a `SHA256SUMS` file with the SHA256 of every installer. Put the installer and `SHA256SUMS` in the same folder and keep the original file name (if your browser renamed the file, rename it back). Then check on a computer:

- Windows (PowerShell): run `(Get-FileHash .\<installer file name> -Algorithm SHA256).Hash` and compare the value with the line for that file in `SHA256SUMS` (upper or lower case does not matter).
- macOS: run `shasum -a 256 --ignore-missing -c SHA256SUMS`. `OK` on the line for your installer means the file matches.
- Linux: run `LC_ALL=C sha256sum --ignore-missing -c SHA256SUMS` and read the result the same way.

## Community and feedback

- Questions: ask in the Telegram group [@clash_sing](https://t.me/clash_sing).
- Releases and announcements: follow the Telegram channel [@clashsing](https://t.me/clashsing).
- Releases and announcements are also posted on X: [@clashsing](https://x.com/clashsing).
- Known issues: see the [known issues page](https://clashsing.com/en/docs/known-issues/) on the website.
- Bugs and feature requests: open an [issue](https://github.com/clash-sing/clash_sing_app/issues) using the form. Do not paste your subscription link; mask node addresses, your exit IP, and local paths that contain your user name in logs and screenshots.
- Security vulnerabilities: do not describe them in an issue; see [SECURITY.md](SECURITY.md) for how to report.

## Acknowledgements

Clash Sing uses these open-source projects:

- [sing-box](https://github.com/SagerNet/sing-box): the proxy core
- [sing-box-for-android](https://github.com/SagerNet/sing-box-for-android) (SFA): the Android service code in flutter_sing_box that runs the core and the VPN is adapted from it
- [sing-geoip](https://github.com/SagerNet/sing-geoip) and [sing-geosite](https://github.com/SagerNet/sing-geosite): the geoip-cn and geosite-cn rule sets used for routing
- [Flutter](https://github.com/flutter/flutter): the UI

The core wrapper is [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) from this organization (open source, GPL-3.0).

## Links

- [LINUX DO](https://linux.do)

## Privacy

- No account, no sign-in.
- The code of the app and of flutter_sing_box has no analytics, telemetry, or crash reporting. The Android build uses Google ML Kit to scan QR codes. Its usage statistics are not sent to `firebaselogging.googleapis.com` or `firebaselogging-pa.googleapis.com`; each time ML Kit loads the scanner, it still logs one API call event through Google Play services (the result code and the time taken, none of the scanned content), which Google Play services uploads to Google; the app cannot turn this one off; see [PRIVACY.md](PRIVACY.md#analytics-and-reporting).
- The app itself connects to these outside addresses (for ML Kit's reporting, see the item above):
  - The subscription URL you enter: when a subscription is added or updated, including scheduled automatic updates and updating a subscription that is past its interval when you connect.
  - The download site `dl.clashsing.com/version.json`: to check for updates; if it cannot be read or its content is not valid, the release page on `github.com` is checked instead. It checks on launch, but not again on a day when an automatic check has already succeeded; on Android phones, tablets, and Windows you can turn this off in Settings (Android TV has no such setting). (from v2.5.0; v2.4.0 and earlier check only the release page on `github.com`, on every launch)
  - The download site `dl.clashsing.com`: on Android and Windows, to download the installer of a new version after you tap "Update" (on Windows, also `SHA256SUMS` and its signature, used to check the installer); if a download or the check fails, they are downloaded from `github.com` instead. (from v2.5.0)
  - `api.ip.sb`, `ipinfo.io`, `ipapi.co`: to show your exit IP on the home screen on Android phones, tablets, and Windows, tried in turn until one responds.
  - `testingcf.jsdelivr.net`: to update the routing rule sets (geoip-cn, geosite-cn).
  - `www.gstatic.com/generate_204`: to test node latency (on Android phones, tablets, and Windows you can set a different URL in global settings or for a single subscription).
  - DNS: while connected, mainland China domains and a few others in Rule mode, and all domains in Direct mode, are sent to both `180.184.2.2` (ByteDance public DNS, plain UDP) and the system DNS; in Global mode, only queries other than address records (such as TXT or MX) for those domains are sent this way. If a subscription names a DNS server by domain name, `223.5.5.5` (Alibaba DNS) resolves that name. This applies to Clash and share-link subscriptions; a native sing-box subscription uses its own DNS and rule set settings (except one the app cannot read and rebuilds from its template; see [PRIVACY.md](PRIVACY.md)).
- When the app checks the download site for updates (from v2.5.0), this project counts these requests per day to estimate how widely the app is used; this project does not store IP addresses or individual requests; see [PRIVACY.md](PRIVACY.md#outside-addresses-the-app-connects-to).

Full details: [PRIVACY.md](PRIVACY.md).

## License

Clash Sing is released under the GPL-3.0 license. See [LICENSE](LICENSE) for the full text.

---

**Disclaimer**: This tool is for learning and research purposes only. Please use it in compliance with local laws and regulations.

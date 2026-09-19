# Android TV 手动验证清单

对应改造计划：`2026-09-18-android-tv-ui`（T1–T11 全部合入后执行本清单）。
逐项勾选；任一项失败请记录：设备/模拟器、复现步骤、实际表现、截图或录屏。

## 1. 模拟器准备

- [ ] 安装 TV 系统镜像并创建 AVD（API 34，TV 1080p 规格）：

  ```bash
  sdkmanager "system-images;android-34;google_apis;x86_64"
  avdmanager create avd -n tv -d "tv_1080p" -k "system-images;android-34;google_apis;x86_64"
  ```

- [ ] 启动模拟器：`emulator -avd tv`
- [ ] 构建 x86_64 调试包并安装（模拟器是 x86_64 ABI，不能装 arm64 包；
      arm64 包留给真机复验）：

  ```bash
  flutter build apk --debug --target-platform android-x64
  adb install build/app/outputs/flutter-apk/app-x64-debug.apk
  ```

## 2. 桌面入口与 banner

- [ ] TV 桌面（Android TV launcher）出现应用条目，banner 图清晰、无拉伸（`tv_banner`）
- [ ] 用遥控器/D-pad 选中 banner 并按 OK，App 以 TV 形态启动（左侧 rail + 右侧内容区，而非手机底部导航）

## 3. 遥控器方向键全流程

模拟器可用屏幕上的 D-pad，或 `adb shell input keyevent`：
DPAD 上/下/左/右 = 19/20/21/22，OK = 23 或 66，返回 = 4。

- [ ] **首焦**：进入任一页面，无需手动定位，第一个可聚焦项自动获得焦点（primary 描边 + 放大）
- [ ] **rail 切换**：内容区左按方向键可回到 rail，上下移动选中项，OK 进入对应页面（首页/节点/订阅/设置四入口）
- [ ] **首页开关**：选中开关卡片按 OK 启动内核；首次触发系统 VPN 授权对话框，用 D-pad 移动到「确定/允许」按 OK 确认；开关状态与内核状态联动正确
- [ ] **节点选择**：节点页方向键在分组/节点列表间移动，OK 切换节点，选中态即时生效
- [ ] **Web 导入**：订阅页选「Web 导入」，页面显示 `http://<TV 局域网 IP>:<随机端口>` 与**该地址的二维码**（两者必须完全一致）；手机扫码或手输地址打开导入页，粘贴订阅链接提交（POST `/import`）后 TV 端收到并完成导入
- [ ] **设置切换主题**：设置页方向键移动到主题项，OK 切换明/暗，界面即时生效
- [ ] **日志滚动**：日志页新日志自动滚动，方向键可上下移动查看历史
- [ ] **焦点恢复**（TvFocusScope）：任一页面正常浏览中，若焦点意外丢失（如聚焦项被移除/焦点被清空），按任一方向键应回到该页首个可聚焦项，而不是完全无响应

## 4. 返回键

- [ ] 从独立页面（订阅编辑、Web 导入、全局设置等）逐级按返回，每按一次弹出一层，不跳层、不直接退出
- [ ] 回到主框架后按返回，走既有退出/确认逻辑，无异常

## 5. 盒子真机复验

在真实 Android TV 盒子（或电视）上安装 arm64 包重复第 2–4 节，另重点关注：

- [ ] **VPN Service**：首次授权后杀进程重启 App，内核能再次拉起；断开/重连开关稳定
- [ ] **非标准 launcher 的 banner 显示**：设备厂商自定义桌面（非原生 Android TV launcher）上 banner 缺省/显示异常时，App 仍可从应用列表正常启动
- [ ] **二维码实扫距离**：Web 导入页的二维码从正常观看距离（约 2–3 米）用手机相机能识别并直接打开导入页；明暗两套主题下都要试（码区固定白底黑模块，理论上不受主题影响，此项即验证该前提）
- [ ] **uiMode 误判回退**：若设备未被识别为 TV（`uiModeManager` 当前 mode 不含 `TELEVISION`），App 应回退手机 UI 且完全可用（底部导航 + 触控/方向键均可操作），不出现 TV/手机混合形态

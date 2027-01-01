#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <wininet.h>

#include <cwchar>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "stopped_notice.h"

namespace {

// 与 Dart 侧 importLinkChannel（lib/src/constants/app_constants.dart）一致
constexpr char kImportLinkChannel[] = "com.cs.clash_sing_app/import_link";

// 与 Dart 侧 stoppedNoticeChannel 一致
constexpr char kStoppedNoticeChannel[] = "com.cs.clash_sing_app/stopped_notice";

constexpr wchar_t kInternetSettingsKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings";

// 窗口显示以前改过尺寸，见 MessageHandler 里的 WM_SIZE
constexpr UINT kResizeContent = WM_APP + 0x100;

// 第一帧以后 Dart 侧一直没有显示窗口时，由它显示
constexpr UINT_PTR kShowFallbackTimer = 0x4353;

// 系统换了桌面（锁屏、解锁、管理员确认窗口打开和关掉）
constexpr UINT kDesktopSwitched = WM_APP + 0x101;

// 点了「代理已断开」通知
constexpr UINT kStoppedNoticeClicked = WM_APP + 0x102;

// 换桌面的通知不带窗口，转给主窗口（一个进程只有一个）
HWND g_desktop_switch_target = nullptr;
void CALLBACK OnDesktopSwitch(HWINEVENTHOOK, DWORD, HWND, LONG, LONG, DWORD,
                              DWORD) {
  ::PostMessage(g_desktop_switch_target, kDesktopSwitched, 0, 0);
}

// 关掉 App 开的系统代理。只认 App 开启时写的样子：已开启，本机地址，例外只有 <local>
// （与 setup.iss 的同名过程一致）。只关开关，地址留着，其余由插件在下次启动时处理。
void DisableLeftoverSystemProxy() {
  DWORD enabled = 0;
  DWORD size = sizeof(enabled);
  if (::RegGetValueW(HKEY_CURRENT_USER, kInternetSettingsKey, L"ProxyEnable",
                     RRF_RT_REG_DWORD, nullptr, &enabled,
                     &size) != ERROR_SUCCESS ||
      enabled == 0) {
    return;
  }
  // 放不下的值不是 App 写的，RegGetValueW 返回 ERROR_MORE_DATA，不动
  wchar_t server[64];
  size = sizeof(server);
  if (::RegGetValueW(HKEY_CURRENT_USER, kInternetSettingsKey, L"ProxyServer",
                     RRF_RT_REG_SZ, nullptr, server, &size) != ERROR_SUCCESS ||
      ::wcsncmp(server, L"127.0.0.1:", 10) != 0) {
    return;
  }
  wchar_t bypass[64];
  size = sizeof(bypass);
  if (::RegGetValueW(HKEY_CURRENT_USER, kInternetSettingsKey, L"ProxyOverride",
                     RRF_RT_REG_SZ, nullptr, bypass, &size) != ERROR_SUCCESS ||
      ::wcscmp(bypass, L"<local>") != 0) {
    return;
  }
  const DWORD disabled = 0;
  if (::RegSetKeyValueW(HKEY_CURRENT_USER, kInternetSettingsKey, L"ProxyEnable",
                        REG_DWORD, &disabled,
                        sizeof(disabled)) != ERROR_SUCCESS) {
    return;
  }
  ::InternetSetOptionW(nullptr, INTERNET_OPTION_SETTINGS_CHANGED, nullptr, 0);
  ::InternetSetOptionW(nullptr, INTERNET_OPTION_REFRESH, nullptr, 0);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             std::optional<std::string> import_link)
    : project_(project) {
  if (import_link) {
    pending_import_links_.push_back(std::move(*import_link));
  }
}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // 一键导入：Dart 第一次来取（takeImportLink）时交出排着的链接，之后收到的推过去（importLink）
  import_link_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kImportLinkChannel,
          &flutter::StandardMethodCodec::GetInstance());
  import_link_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "takeImportLink") {
          result->NotImplemented();
          return;
        }
        flutter::EncodableList links;
        for (auto& link : pending_import_links_) {
          links.emplace_back(std::move(link));
        }
        pending_import_links_.clear();
        import_link_taken_ = true;
        result->Success(flutter::EncodableValue(std::move(links)));
      });
  // 「代理已断开」通知：Dart 决定发（show）和收（hide），点了以后告诉 Dart（open）
  stopped_notice_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kStoppedNoticeChannel,
          &flutter::StandardMethodCodec::GetInstance());
  stopped_notice_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "hide") {
          stopped_notice::Hide();
          result->Success();
          return;
        }
        const auto* texts =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() != "show" || texts == nullptr) {
          result->NotImplemented();
          return;
        }
        const auto text = [texts](const char* key) {
          const auto it = texts->find(flutter::EncodableValue(key));
          const auto* value = it == texts->end()
                                  ? nullptr
                                  : std::get_if<std::string>(&it->second);
          return value ? *value : std::string();
        };
        const HRESULT shown = stopped_notice::Show(
            GetHandle(), kStoppedNoticeClicked, text("title"), text("body"));
        if (SUCCEEDED(shown)) {
          result->Success();
        } else {
          result->Error("stopped_notice", std::to_string(shown));
        }
      });
  // 第二个实例按这个属性找到主窗口，把链接转过来（main.cpp）
  ::SetPropW(GetHandle(), kMainWindowProp, reinterpret_cast<HANDLE>(1));
  // App 以管理员身份运行时，浏览器拉起的第二个实例权限更低：它能打开单实例互斥体，
  // 但 UIPI 默认拦下它发来的 WM_COPYDATA。放行后只认 kImportLinkCopyData，
  // 链接仍要 Dart 校验、用户点保存
  ::ChangeWindowMessageFilterEx(GetHandle(), WM_COPYDATA, MSGFLT_ALLOW,
                                nullptr);

  g_desktop_switch_target = GetHandle();
  desktop_hook_ = ::SetWinEventHook(
      EVENT_SYSTEM_DESKTOPSWITCH, EVENT_SYSTEM_DESKTOPSWITCH, nullptr,
      OnDesktopSwitch, 0, 0, WINEVENT_OUTOFCONTEXT);

  // 开机自启（带 --autostart 启动）时窗口不弹出来，只在托盘里；托盘没起来时由 Dart 侧显示
  // （见 auto_start_service.dart 和 main.dart）
  const bool start_hidden = ::wcsstr(::GetCommandLineW(), L"--autostart") != nullptr;
  flutter_controller_->engine()->SetNextFrameCallback([this, start_hidden]() {
    first_frame_shown_ = true;
    // 窗口由 Dart 侧显示（可能要按上次的状态最大化），也是在这一帧以后，两边谁先谁后不一定。
    // 这里马上 Show() 的话，会先按普通尺寸显示再最大化，闪一下黑边。
    // 所以等 1 秒，那时还没显示（Dart 侧显示之前出错）才兜底；显示过就由 SyncVisibility 取消
    if (!start_hidden) ::SetTimer(GetHandle(), kShowFallbackTimer, 1000, nullptr);
    SyncVisibility();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (desktop_hook_) {
    ::UnhookWinEvent(desktop_hook_);
    desktop_hook_ = nullptr;
  }
  import_link_channel_ = nullptr;
  stopped_notice_channel_ = nullptr;
  // App 退出以后点它没有反应，不留着
  stopped_notice::Hide();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::OnImportLink(std::string link) {
  if (import_link_taken_ && import_link_channel_) {
    import_link_channel_->InvokeMethod(
        "importLink", std::make_unique<flutter::EncodableValue>(std::move(link)));
  } else {
    pending_import_links_.push_back(std::move(link));
  }
}

void FlutterWindow::SyncVisibility() {
  const bool visible =
      ::IsWindowVisible(GetHandle()) && !::IsIconic(GetHandle());
  if (visible) ::KillTimer(GetHandle(), kShowFallbackTimer);
  for (HWND window :
       {GetHandle(), flutter_controller_->view()->GetNativeWindow()}) {
    flutter_controller_->engine()->ProcessExternalWindowMessage(
        window, WM_SHOWWINDOW, visible, 0);
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // 第二个实例转来的一键导入链接（main.cpp）。先于插件处理：别的 WM_COPYDATA 照常交给它们。
  // 只收合法的 UTF-8：交给 Dart 的字符串解码失败时，同一批排着的链接都取不到。
  // 不收的返回 FALSE，发送方据此知道没转过去
  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data != nullptr && data->dwData == kImportLinkCopyData) {
      const auto* bytes = static_cast<const char*>(data->lpData);
      // 通道已关（窗口正在销毁）时也不收：收下就随窗口一起丢了
      if (!import_link_channel_ || bytes == nullptr || data->cbData == 0 ||
          data->cbData > kMaxImportLinkBytes ||
          ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, bytes,
                                static_cast<int>(data->cbData), nullptr,
                                0) == 0) {
        return FALSE;
      }
      OnImportLink(std::string(bytes, data->cbData));
      return TRUE;
    }
  }

  // 窗口销毁时去掉主窗口属性。在这里用消息带来的 hwnd：基类处理 WM_DESTROY 时先把
  // 句柄清空再调 OnDestroy，那里已经拿不到句柄
  if (message == WM_DESTROY) {
    ::RemovePropW(hwnd, kMainWindowProp);
  }

  // 重启、关机：内核随系统停掉，系统代理还指向它的话，下次登录后打开 App 之前浏览器上不了网。
  // 注销、开着「快速启动」关机时，内核在下次登录后还在后台服务里运行，这里也一律关掉：
  // 下次打开 App 时插件恢复成已连接，并重新开启系统代理。
  // 在这里同步做完，不交给 Dart：这条消息返回后进程随时会被结束。wparam 为 FALSE 是会话没有结束；
  // 带 ENDSESSION_CLOSEAPP 的是只关本程序（如安装程序要替换它的文件），电脑不关，内核还在运行
  if (message == WM_ENDSESSION && wparam != FALSE &&
      (lparam & ENDSESSION_CLOSEAPP) == 0) {
    DisableLeftoverSystemProxy();
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;

    // 盖着时画的最后一帧不会显示出来，之后内容没再变的话，回来以后画面停在旧的样子：重画一帧。
    // 不能当成隐藏再显示：那样输入框会重新得到焦点，里面的字被全选
    case kDesktopSwitched:
      if (flutter_controller_) flutter_controller_->ForceRedraw();
      return 0;

    case kStoppedNoticeClicked:
      if (stopped_notice_channel_) {
        stopped_notice_channel_->InvokeMethod("open", nullptr);
      }
      return 0;

    case WM_TIMER:
      if (wparam != kShowFallbackTimer) break;
      ::KillTimer(hwnd, kShowFallbackTimer);
      Show();
      return 0;

    // 子窗口每改一次尺寸，引擎都停下来等新尺寸的画面；第一帧以前没有画面，每次白等 100 毫秒。
    // Dart 启动时接连改两次（去掉标题栏、恢复上次的尺寸），推迟到两次都改完再改子窗口，只等一次。
    // 已经显示出来的（最大化启动）不推迟：内容还是小尺寸，四周会先露出黑底
    case WM_SIZE:
      if (!first_frame_shown_ && !::IsWindowVisible(hwnd)) {
        ::PostMessage(hwnd, kResizeContent, 0, 0);
        return 0;
      }
      break;
    case kResizeContent:
      return Win32Window::MessageHandler(hwnd, WM_SIZE, 0, 0);

    // 显示、隐藏、改尺寸都有这条消息。不看 WM_SHOWWINDOW：用 SetWindowPos 显示窗口
    // （main.cpp 唤醒已有实例）时没有它。基类处理时发出 WM_SIZE，引擎收到就当成看得见，所以放在后面。
    // 第一帧以前不告诉：引擎停了，第一帧就画不出来
    case WM_WINDOWPOSCHANGED: {
      const LRESULT result =
          Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      if (first_frame_shown_ && flutter_controller_) SyncVisibility();
      return result;
    }

    // 引擎收到新的缩放只记下来，下一次收到尺寸才告诉界面。最大化时尺寸先变、缩放后到，之后没有新的尺寸：
    // 内容停在旧的大小。所以按现在的尺寸再发一次；引擎收到尺寸就当成看得见，再告诉它实际看不看得见
    case WM_DPICHANGED: {
      const LRESULT result =
          Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      if (flutter_controller_) {
        const HWND view = flutter_controller_->view()->GetNativeWindow();
        RECT size;
        ::GetClientRect(view, &size);
        ::SendMessage(view, WM_SIZE, SIZE_RESTORED,
                      MAKELPARAM(size.right, size.bottom));
        if (first_frame_shown_) SyncVisibility();
      }
      return result;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cstring>
#include <optional>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

// 单实例命名互斥体。命名对象默认位于会话本地命名空间(等价于 Local 前缀),
// 多用户/远程桌面会话互不干扰。
constexpr wchar_t kSingleInstanceMutex[] = L"clash_sing_app.single_instance";

// 判断窗口是否属于本应用的另一实例:窗口所属进程的可执行文件路径与
// 当前进程一致。不依赖窗口类名(Flutter 模板给所有应用注册同一个类名)
// 或标题(可能被 window_manager 动态修改),避免误唤醒其他应用。
bool IsOwnedBySameExe(HWND hwnd) {
  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  wchar_t window_exe[MAX_PATH] = {0};
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) {
    return false;
  }
  DWORD size = MAX_PATH;
  BOOL ok = ::QueryFullProcessImageNameW(process, 0, window_exe, &size);
  ::CloseHandle(process);
  if (!ok) {
    return false;
  }
  wchar_t self_exe[MAX_PATH] = {0};
  ::GetModuleFileNameW(nullptr, self_exe, MAX_PATH);
  return ::CompareStringOrdinal(window_exe, -1, self_exe, -1, TRUE) ==
         CSTR_EQUAL;
}

struct FindMainWindowContext {
  HWND visible = nullptr;
  HWND hidden = nullptr;
};

// 枚举回调:记录属于本应用的主窗口(带 FlutterWindow::kMainWindowProp,
// 不算插件建的隐藏窗口),优先可见窗口(主窗口隐藏到托盘时会落入 hidden 兜底)。
BOOL CALLBACK FindMainWindowProc(HWND hwnd, LPARAM lparam) {
  auto* ctx = reinterpret_cast<FindMainWindowContext*>(lparam);
  if (::GetPropW(hwnd, FlutterWindow::kMainWindowProp) == nullptr ||
      !IsOwnedBySameExe(hwnd)) {
    return TRUE;
  }
  if (::IsWindowVisible(hwnd)) {
    ctx->visible = hwnd;
    return FALSE;
  }
  if (ctx->hidden == nullptr) {
    ctx->hidden = hwnd;
  }
  return TRUE;
}

HWND FindExistingWindow() {
  FindMainWindowContext ctx;
  ::EnumWindows(FindMainWindowProc, reinterpret_cast<LPARAM>(&ctx));
  return ctx.visible != nullptr ? ctx.visible : ctx.hidden;
}

// 命令行里的一键导入链接(安装器注册的 clash:// 等协议,见 setup.iss)。
// 只按 scheme 认出来,校验交给 Dart(lib/src/common/import_link.dart)。
// 超过 kMaxImportLinkBytes 的不认:冷启动和转给已有实例用同一个上限。
std::optional<std::string> FindImportLinkArg(
    const std::vector<std::string>& args) {
  static const char* const kSchemes[] = {"clash://", "clashmeta://",
                                         "sing-box://"};
  for (const auto& arg : args) {
    for (const char* scheme : kSchemes) {
      const size_t length = strlen(scheme);
      if (arg.size() > length &&
          arg.size() <= FlutterWindow::kMaxImportLinkBytes &&
          _strnicmp(arg.c_str(), scheme, length) == 0) {
        return arg;
      }
    }
  }
  return std::nullopt;
}

// 把一键导入链接转给已在运行的实例。它可能还在启动、主窗口还没建好,
// 找窗口和发送一共最多等 5 秒。
void SendImportLinkToExistingWindow(const std::string& link) {
  const ULONGLONG deadline = ::GetTickCount64() + 5000;
  for (;;) {
    HWND existing = FindExistingWindow();
    ULONGLONG now = ::GetTickCount64();
    if (now >= deadline) {
      return;
    }
    if (existing != nullptr) {
      COPYDATASTRUCT data = {};
      data.dwData = FlutterWindow::kImportLinkCopyData;
      data.cbData = static_cast<DWORD>(link.size());
      data.lpData = const_cast<char*>(link.data());
      DWORD_PTR result = 0;
      if (::SendMessageTimeoutW(existing, WM_COPYDATA, 0,
                                reinterpret_cast<LPARAM>(&data),
                                SMTO_ABORTIFHUNG,
                                static_cast<UINT>(deadline - now),
                                &result) != 0 &&
          result == TRUE) {
        return;
      }
      now = ::GetTickCount64();
      if (now >= deadline) {
        return;
      }
    }
    ::Sleep(static_cast<DWORD>(std::min<ULONGLONG>(100, deadline - now)));
  }
}

// 唤醒已有实例的主窗口:恢复最小化/托盘隐藏状态并拉到前台。
void ActivateExistingWindow() {
  HWND existing = FindExistingWindow();
  if (existing == nullptr) {
    return;
  }
  if (::IsIconic(existing)) {
    ::ShowWindow(existing, SW_RESTORE);
  } else {
    // 不用 ShowWindow(SW_SHOW)：本进程第一次调用它时，系统会换成启动方指定的显示方式
    // （双击图标是 SW_SHOWNORMAL），最大化和贴边的窗口会被还原成普通尺寸
    ::SetWindowPos(existing, nullptr, 0, 0, 0, 0,
                   SWP_SHOWWINDOW | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER);
  }
  ::SetForegroundWindow(existing);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  std::optional<std::string> import_link =
      FindImportLinkArg(command_line_arguments);

  // 单实例保护:已有实例运行时唤醒其窗口(带着一键导入链接的先把链接转过去),
  // 本进程静默退出。
  // 互斥体句柄随进程结束由内核自动释放(崩溃亦不残留),无需额外清理。
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutex);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    // 判定完就放开：转交最长要等 5 秒，这期间已有实例退出的话，
    // 互斥体随它消失，再启动的实例能成为新的主实例
    ::CloseHandle(single_instance_mutex);
    if (import_link) {
      SendImportLinkToExistingWindow(*import_link);
    }
    ActivateExistingWindow();
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  // 用 Skia 画界面。没有显卡加速的电脑（虚拟机、远程桌面、缺显卡驱动）上，Impeller 每画
  // 一帧用的 CPU 是 Skia 的十倍左右。这个开关以后会被 Flutter 去掉：升级 Flutter 时重新
  // 比一次，Impeller 不再更费就删掉这一行。
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, std::move(import_link));
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"clash_sing_app", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}

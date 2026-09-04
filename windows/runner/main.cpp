#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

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

// 枚举回调:记录属于本应用的窗口,优先可见窗口(主窗口隐藏到托盘时
// 会落入 hidden 兜底)。
BOOL CALLBACK FindMainWindowProc(HWND hwnd, LPARAM lparam) {
  auto* ctx = reinterpret_cast<FindMainWindowContext*>(lparam);
  if (!IsOwnedBySameExe(hwnd)) {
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

// 唤醒已有实例的主窗口:恢复最小化/托盘隐藏状态并拉到前台。
void ActivateExistingWindow() {
  FindMainWindowContext ctx;
  ::EnumWindows(FindMainWindowProc, reinterpret_cast<LPARAM>(&ctx));
  HWND existing = ctx.visible != nullptr ? ctx.visible : ctx.hidden;
  if (existing == nullptr) {
    return;
  }
  ::ShowWindow(existing, ::IsIconic(existing) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(existing);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // 单实例保护:已有实例运行时唤醒其窗口,本进程静默退出。
  // 互斥体句柄随进程结束由内核自动释放(崩溃亦不残留),无需额外清理。
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutex);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    ActivateExistingWindow();
    ::CloseHandle(single_instance_mutex);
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

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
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

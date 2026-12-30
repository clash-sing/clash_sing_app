#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // 主窗口上的窗口属性：第二个实例按它找到要转交一键导入链接的窗口（main.cpp）。
  static constexpr wchar_t kMainWindowProp[] = L"clash_sing_app.main_window";
  // 第二个实例用 WM_COPYDATA 转交一键导入链接（UTF-8）时 dwData 的取值。
  static constexpr ULONG_PTR kImportLinkCopyData = 0x43534C4B;  // 'CSLK'
  // 一条一键导入链接的长度上限（字节）：再长的不是订阅链接，不收。
  static constexpr DWORD kMaxImportLinkBytes = 64 * 1024;

  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // |import_link|：启动这个进程的一键导入链接（命令行里带的），交给 Dart 之前先排着。
  explicit FlutterWindow(const flutter::DartProject& project,
                         std::optional<std::string> import_link = std::nullopt);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // 收到一键导入链接：Dart 还没来取（takeImportLink）时排着，取过以后直接推过去（importLink）。
  void OnImportLink(std::string link);

  // 告诉引擎窗口现在看不看得见：收进托盘后它停止出帧，应用的生命周期变成 hidden。
  // 引擎把外层窗口和子窗口分开记，隐藏外层窗口时子窗口收不到消息，所以两个都告诉。
  void SyncVisibility();

  // The project to run.
  flutter::DartProject project_;

  // 一键导入链接交给 Dart 的通道，与 Android 同名同方法（lib/src/common/import_link_service.dart）。
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      import_link_channel_;
  // Dart 来取之前收到的链接，按到达顺序。
  std::vector<std::string> pending_import_links_;
  // Dart 已经来取过：之后收到的直接推过去。
  bool import_link_taken_ = false;

  // 「代理已断开」通知的通道（lib/src/desktop/stopped_notice.dart）
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      stopped_notice_channel_;

  // 第一帧已经画出来
  bool first_frame_shown_ = false;

  // 系统换桌面的通知
  HWINEVENTHOOK desktop_hook_ = nullptr;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_

#include "stopped_notice.h"

#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

#include <cwchar>

namespace stopped_notice {
namespace {

using winrt::Windows::UI::Notifications::ToastNotification;
using winrt::Windows::UI::Notifications::ToastNotificationManager;
using winrt::Windows::UI::Notifications::ToastTemplateType;

// 通知归到这个名下。卸载时 setup.iss 按同一个名字清掉登记
constexpr wchar_t kAppId[] = L"com.clashsing.clash_sing_app";
constexpr wchar_t kTag[] = L"stopped";
// 收掉通知时分组不能为空
constexpr wchar_t kGroup[] = L"proxy";

// 发出去的那一条：放掉的话，点它就收不到了
ToastNotification g_toast{nullptr};

// 没有打包的程序要先登记名字和图标，通知上才写着「Clash Sing」。路径会随安装位置变，每次都写
void Register() {
  wchar_t path[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return;
  const std::wstring exe(path);
  const std::wstring icon =
      exe.substr(0, exe.rfind(L'\\')) +
      L"\\data\\flutter_assets\\assets\\desktop\\logo.ico";
  const std::wstring key =
      std::wstring(L"Software\\Classes\\AppUserModelId\\") + kAppId;
  const auto set = [&key](const wchar_t* name, const wchar_t* value) {
    ::RegSetKeyValueW(
        HKEY_CURRENT_USER, key.c_str(), name, REG_SZ, value,
        static_cast<DWORD>((std::wcslen(value) + 1) * sizeof(wchar_t)));
  };
  set(L"DisplayName", L"Clash Sing");
  set(L"IconUri", icon.c_str());
}

}  // namespace

HRESULT Show(HWND window, UINT clicked, const std::string& title,
             const std::string& body) {
  try {
    Register();
    const auto xml = ToastNotificationManager::GetTemplateContent(
        ToastTemplateType::ToastText02);
    const auto texts = xml.GetElementsByTagName(L"text");
    texts.Item(0).AppendChild(xml.CreateTextNode(winrt::to_hstring(title)));
    texts.Item(1).AppendChild(xml.CreateTextNode(winrt::to_hstring(body)));
    ToastNotification toast(xml);
    toast.Tag(kTag);
    toast.Group(kGroup);
    // 在别的线程上来，转给主窗口
    toast.Activated([window, clicked](const auto&, const auto&) {
      ::PostMessageW(window, clicked, 0, 0);
    });
    ToastNotificationManager::CreateToastNotifier(kAppId).Show(toast);
    g_toast = toast;
    return S_OK;
  } catch (const winrt::hresult_error& error) {
    return error.code();
  }
}

void Hide() {
  if (!g_toast) return;
  g_toast = nullptr;
  try {
    ToastNotificationManager::History().Remove(kTag, kGroup, kAppId);
  } catch (const winrt::hresult_error&) {
    // 用户已经关掉了
  }
}

}  // namespace stopped_notice

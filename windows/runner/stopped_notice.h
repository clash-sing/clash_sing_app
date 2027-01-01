#ifndef RUNNER_STOPPED_NOTICE_H_
#define RUNNER_STOPPED_NOTICE_H_

#include <windows.h>

#include <string>

// 「代理已断开」的系统通知（什么时候发、写什么由 lib/src/desktop/stopped_notice.dart 决定）。
namespace stopped_notice {

// 发一条，已经有的换掉。|title|、|body| 是 UTF-8。点了以后给 |window| 发 |clicked|。
HRESULT Show(HWND window, UINT clicked, const std::string& title,
             const std::string& body);

// 收掉这个进程发过的那一条；没有发过时什么都不做。
void Hide();

}  // namespace stopped_notice

#endif  // RUNNER_STOPPED_NOTICE_H_

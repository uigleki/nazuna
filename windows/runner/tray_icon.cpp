#include "tray_icon.h"

#include <shellapi.h>
#include <windowsx.h>

#include <utility>

#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kIconId = 1;

NOTIFYICONDATAW DataFor(HWND window) {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = kIconId;
  return data;
}

}  // namespace

TrayIcon::TrayIcon(HWND window,
                   std::function<void(const std::string&)> on_command)
    : window_(window),
      on_command_(std::move(on_command)),
      taskbar_created_(::RegisterWindowMessageW(L"TaskbarCreated")) {}

TrayIcon::~TrayIcon() {
  Remove();
}

void TrayIcon::SetItems(std::vector<TrayItem> items) {
  items_ = std::move(items);
  if (items_.empty()) {
    Remove();
    return;
  }
  if (icon_ != nullptr) {
    return;
  }
  const UINT dpi = ::GetDpiForWindow(window_);
  icon_ = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetricsForDpi(SM_CXSMICON, dpi),
      ::GetSystemMetricsForDpi(SM_CYSMICON, dpi), LR_DEFAULTCOLOR));
  if (icon_ != nullptr) {
    Add();
  }
}

void TrayIcon::Add() {
  NOTIFYICONDATAW data = DataFor(window_);
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = icon_;
  wcscpy_s(data.szTip, L"Nazuna");
  ::Shell_NotifyIconW(NIM_ADD, &data);
  data.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &data);
}

void TrayIcon::Remove() {
  if (icon_ == nullptr) {
    return;
  }
  NOTIFYICONDATAW data = DataFor(window_);
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  ::DestroyIcon(icon_);
  icon_ = nullptr;
}

bool TrayIcon::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  // Explorer forgets every icon when it restarts
  if (message == taskbar_created_ && icon_ != nullptr) {
    Add();
    return true;
  }
  if (message != kTrayMessage) {
    return false;
  }
  switch (LOWORD(lparam)) {
    case NIN_SELECT:
    case NIN_KEYSELECT:
      on_command_("show");
      break;
    case WM_CONTEXTMENU:
      ShowMenu(GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam));
      break;
  }
  return true;
}

void TrayIcon::ShowMenu(int x, int y) {
  // The items may change while the menu is open
  const std::vector<TrayItem> items = items_;
  HMENU menu = ::CreatePopupMenu();
  for (size_t i = 0; i < items.size(); i++) {
    std::wstring label;
    for (wchar_t c : items[i].label) {
      label.append(c == L'&' ? 2 : 1, c);
    }
    ::AppendMenuW(menu, MF_STRING | (items[i].enabled ? 0 : MF_GRAYED), i + 1,
                  label.c_str());
  }
  // Without this, a click elsewhere would leave the menu open.
  ::SetForegroundWindow(window_);
  const int chosen =
      ::TrackPopupMenuEx(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                         x, y, window_, nullptr);
  ::PostMessageW(window_, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  if (chosen > 0) {
    on_command_(items[chosen - 1].command);
  }
}

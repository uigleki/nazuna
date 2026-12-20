#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <functional>
#include <string>
#include <vector>

struct TrayItem {
  std::string command;
  std::wstring label;
  bool enabled;
};

// The icon in the notification area, with a menu.
class TrayIcon {
 public:
  // Runs |on_command| with the command of a chosen item, or "show" for a click
  // on the icon itself.
  TrayIcon(HWND window, std::function<void(const std::string&)> on_command);
  ~TrayIcon();

  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  // Puts the icon there with the first items, and takes it away without any.
  // Returns whether it is there.
  bool SetItems(std::vector<TrayItem> items);

  // Returns whether the message was for the icon.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  void Add();
  void Remove();
  void ShowMenu(int x, int y);

  HWND window_;
  std::function<void(const std::string&)> on_command_;
  std::vector<TrayItem> items_;
  UINT taskbar_created_;
  HICON icon_ = nullptr;
  bool added_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_

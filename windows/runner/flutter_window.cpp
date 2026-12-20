#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include "file_dialogs.h"
#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr UINT kRaiseMessage = WM_APP + 2;
constexpr UINT kQuitMessage = WM_APP + 3;

const EncodableValue& Get(const EncodableMap& map, const char* key) {
  return map.at(EncodableValue(key));
}

std::string StringArgument(
    const flutter::MethodCall<EncodableValue>& call, const char* key) {
  return std::get<std::string>(
      Get(std::get<EncodableMap>(*call.arguments()), key));
}

EncodableValue PathValue(const std::optional<std::string>& path) {
  return path ? EncodableValue(*path) : EncodableValue();
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::ShowRunning() {
  HWND window = FindRunning();
  if (window == nullptr) {
    return false;
  }
  // Windows only lets the program the user just started pass the focus on
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  ::AllowSetForegroundWindow(process);
  return ::PostMessageW(window, kRaiseMessage, 0, 0);
}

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
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      flutter_controller_->engine()->messenger(), "nazuna/platform",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) { OnCall(call, std::move(result)); });
  tray_ = std::make_unique<TrayIcon>(
      GetHandle(), [this](const std::string& command) {
        channel_->InvokeMethod("tray",
                               std::make_unique<EncodableValue>(command));
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  tray_ = nullptr;
  channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::OnCall(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "pickFolder") {
    result->Success(PathValue(PickFolder(GetHandle())));
  } else if (method == "openPlaylist") {
    result->Success(PathValue(OpenPlaylist(GetHandle())));
  } else if (method == "savePlaylist") {
    result->Success(
        PathValue(SavePlaylist(GetHandle(), StringArgument(call, "name"))));
  } else if (method == "openUrl") {
    ::ShellExecuteW(GetHandle(), L"open",
                    Utf16FromUtf8(StringArgument(call, "url")).c_str(), nullptr,
                    nullptr, SW_SHOWNORMAL);
    result->Success();
  } else if (method == "showTray") {
    std::vector<TrayItem> items;
    for (const EncodableValue& value :
         std::get<EncodableList>(*call.arguments())) {
      const auto& item = std::get<EncodableMap>(value);
      items.push_back(
          {std::get<std::string>(Get(item, "command")),
           Utf16FromUtf8(std::get<std::string>(Get(item, "label"))),
           std::get<bool>(Get(item, "enabled"))});
    }
    result->Success(EncodableValue(tray_->SetItems(std::move(items))));
  } else if (method == "raise") {
    Raise();
    result->Success();
  } else if (method == "hide") {
    ::ShowWindow(GetHandle(), SW_HIDE);
    result->Success();
  } else if (method == "quit") {
    // The engine can't be destroyed while it waits for this call
    ::PostMessageW(GetHandle(), kQuitMessage, 0, 0);
    result->Success();
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::Raise() {
  HWND window = GetHandle();
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
  flutter_controller_->ForceRedraw();
  channel_->InvokeMethod("shown", nullptr);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (channel_) {
    if (tray_ && tray_->HandleMessage(message, wparam, lparam)) {
      return 0;
    }
    switch (message) {
      case WM_CLOSE:
        // Dart decides whether closing hides the window or quits.
        // Flutter must not see it, or it would quit by itself.
        channel_->InvokeMethod("closing", nullptr);
        return 0;
      case kRaiseMessage:
        Raise();
        return 0;
      case kQuitMessage:
        // Dart has saved everything.
        // Destroying the engine would crash in mpv_audio_kit 0.8.3, whose plugin still uses the messenger when it goes.
        tray_ = nullptr;
        ::TerminateProcess(::GetCurrentProcess(), EXIT_SUCCESS);
        return 0;
    }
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
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

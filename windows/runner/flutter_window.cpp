#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <imm.h>

#include <optional>
#include <sstream>
#include <string>
#include <utility>

#include "flutter/generated_plugin_registrant.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;

constexpr UINT kRaiseMessage = WM_APP + 1;
constexpr UINT kQuitMessage = WM_APP + 2;

// Marks a WM_COPYDATA message with the paths of files, a line each.
constexpr ULONG_PTR kOpenFiles = 1;

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::ShowRunning(const std::vector<std::string>& files) {
  HWND window = FindRunning();
  if (window == nullptr) {
    return false;
  }
  // Windows only lets the program the user just started pass the focus on
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  ::AllowSetForegroundWindow(process);
  if (!::PostMessageW(window, kRaiseMessage, 0, 0)) {
    return false;
  }
  if (!files.empty()) {
    std::string lines;
    for (const std::string& file : files) {
      lines += file + '\n';
    }
    COPYDATASTRUCT data = {kOpenFiles, static_cast<DWORD>(lines.size()),
                           lines.data()};
    ::SendMessageW(window, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data));
  }
  return true;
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
  if (method == "raise") {
    Raise();
    result->Success();
  } else if (method == "hide") {
    ::ShowWindow(GetHandle(), SW_HIDE);
    result->Success();
  } else if (method == "quit") {
    // The engine can't be destroyed while it waits for this call
    ::PostMessageW(GetHandle(), kQuitMessage, 0, 0);
    result->Success();
  } else if (method == "inputMethod") {
    // Each window has its own, and the keys go to the one of the view
    ::ImmAssociateContextEx(flutter_controller_->view()->GetNativeWindow(),
                            nullptr,
                            std::get<bool>(*call.arguments()) ? IACE_DEFAULT : 0);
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

void FlutterWindow::Open(const COPYDATASTRUCT& files) {
  std::istringstream lines(
      std::string(static_cast<const char*>(files.lpData), files.cbData));
  EncodableList paths;
  for (std::string path; std::getline(lines, path);) {
    paths.push_back(EncodableValue(path));
  }
  channel_->InvokeMethod("open", std::make_unique<EncodableValue>(paths));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (channel_) {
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
        Destroy();
        return 0;
      case WM_COPYDATA: {
        const auto& data = *reinterpret_cast<const COPYDATASTRUCT*>(lparam);
        if (data.dwData != kOpenFiles) {
          break;
        }
        Open(data);
        return TRUE;
      }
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

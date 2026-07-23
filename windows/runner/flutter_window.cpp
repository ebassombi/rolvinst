#include "flutter_window.h"

#include <flutter/generated_plugin_registrant.h>

#include <optional>

#include "win_printer.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project) : project_(project) {}

FlutterWindow::~FlutterWindow() = default;

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  printer_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "com.coldroom.erp/printer",
      &flutter::StandardMethodCodec::GetInstance());

  printer_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != "printBytes") {
          result->NotImplemented();
          return;
        }

        const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
        if (!arguments) {
          result->Error("PRINT_ERROR", "Missing print arguments");
          return;
        }

        const auto transport = std::get<std::string>(arguments->at(flutter::EncodableValue("transport")));
        const auto address = std::get<std::string>(arguments->at(flutter::EncodableValue("address")));
        const auto bytes = std::get<std::vector<uint8_t>>(arguments->at(flutter::EncodableValue("bytes")));
        const bool ok = WinPrinter::PrintRaw(transport, address, bytes.data(), bytes.size());
        if (ok) {
          result->Success();
        } else {
          result->Error("PRINT_ERROR", "Windows print failed");
        }
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  flutter_controller_->engine()->SetNextFrameCallback([&]() { this->Show(); });
  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }
  Win32Window::OnDestroy();
}

LRESULT FlutterWindow::MessageHandler(HWND hwnd, UINT const message, WPARAM const wparam, LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result = flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam, lparam);
    if (result) {
      return *result;
    }
  }
  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

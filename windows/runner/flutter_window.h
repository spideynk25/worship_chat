#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <shellapi.h>

#include <memory>
#include <string>
#include <vector>

#include "desktop_photo_widget.h"
#include "win32_window.h"

// A window that hosts the Flutter view and bridges desktop media intake.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SetupMediaChannel();
  void SetupDeviceChannel();
  void HandleDroppedFiles(HDROP hDrop);
  std::vector<std::string> ReadClipboardMediaPaths();
  bool WriteClipboardImage(const std::string& utf8_path,
                           const std::vector<uint8_t>& png_bytes);
  std::string WriteTempBytes(const void* data, size_t size,
                             const std::wstring& extension);
  static LRESULT CALLBACK DropSubclassProc(HWND hwnd, UINT message,
                                           WPARAM wparam, LPARAM lparam,
                                           UINT_PTR subclass_id,
                                           DWORD_PTR ref_data);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Channel for drag-and-drop and clipboard image/video intake.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      media_channel_;

  // Channel for desktop device integration (wallpaper, file manager reveal).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      device_channel_;

  // Channel emitting Home / Desktop photo widget actions back to Dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      widget_events_channel_;

  std::unique_ptr<DesktopPhotoWidget> desktop_widget_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_

#include "flutter_window.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstring>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

constexpr UINT_PTR kDropSubclassId = 101;
constexpr const char kDesktopMediaChannel[] =
    "worship_chat/desktop_media_intake";
constexpr const char kDeviceChannel[] = "worship_chat/device";
constexpr const char kWidgetEventsChannel[] = "worship_chat/home_widget_events";

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return {};
  const int required = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (required <= 0) return {};
  std::wstring wide(static_cast<size_t>(required), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      wide.data(), required);
  return wide;
}

bool ApplyWindowsWallpaper(const std::string& raw_path,
                           const std::string& style) {
  std::wstring wide_src = Utf16FromUtf8(raw_path);
  if (wide_src.empty() ||
      GetFileAttributesW(wide_src.c_str()) == INVALID_FILE_ATTRIBUTES) {
    return false;
  }

  std::wstring wallpaper_style = L"10";  // Fill
  if (style == "fit") {
    wallpaper_style = L"6";
  } else if (style == "stretch") {
    wallpaper_style = L"2";
  } else if (style == "center") {
    wallpaper_style = L"0";
  }

  HKEY hKey = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Control Panel\\Desktop", 0,
                    KEY_SET_VALUE, &hKey) == ERROR_SUCCESS) {
    RegSetValueExW(
        hKey, L"WallpaperStyle", 0, REG_SZ,
        reinterpret_cast<const BYTE*>(wallpaper_style.c_str()),
        static_cast<DWORD>((wallpaper_style.size() + 1) * sizeof(wchar_t)));
    const wchar_t tile_zero[] = L"0";
    RegSetValueExW(hKey, L"TileWallpaper", 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(tile_zero),
                   sizeof(tile_zero));
    RegCloseKey(hKey);
  }

  wchar_t local_app_data[MAX_PATH] = {0};
  std::wstring dest_dir;
  DWORD env_len = GetEnvironmentVariableW(L"LOCALAPPDATA", local_app_data,
                                          MAX_PATH);
  if (env_len > 0 && env_len < MAX_PATH) {
    dest_dir = std::wstring(local_app_data) + L"\\Worship Chat";
    CreateDirectoryW(dest_dir.c_str(), nullptr);
    dest_dir += L"\\wallpaper";
    CreateDirectoryW(dest_dir.c_str(), nullptr);
  } else {
    wchar_t temp_dir[MAX_PATH] = {0};
    if (GetTempPathW(MAX_PATH, temp_dir) > 0) {
      dest_dir = std::wstring(temp_dir) + L"worship_chat_wallpaper";
      CreateDirectoryW(dest_dir.c_str(), nullptr);
    }
  }

  std::wstring target_path = wide_src;
  if (!dest_dir.empty()) {
    size_t dot_pos = wide_src.find_last_of(L'.');
    std::wstring ext = (dot_pos != std::wstring::npos)
                           ? wide_src.substr(dot_pos)
                           : L".png";
    std::wstring dest_file =
        dest_dir + L"\\desktop_wallpaper_" +
        std::to_wstring(GetTickCount64()) + ext;
    if (CopyFileW(wide_src.c_str(), dest_file.c_str(), FALSE)) {
      target_path = std::move(dest_file);
    }
  }

  return SystemParametersInfoW(
             SPI_SETDESKWALLPAPER, 0,
             const_cast<LPWSTR>(target_path.c_str()),
             SPIF_UPDATEINIFILE | SPIF_SENDCHANGE) != FALSE;
}

std::vector<std::string> ExtractDropPaths(HDROP hDrop) {
  std::vector<std::string> paths;
  if (hDrop == nullptr) return paths;

  const UINT file_count = DragQueryFileW(hDrop, 0xFFFFFFFF, nullptr, 0);
  for (UINT i = 0; i < file_count; ++i) {
    const UINT char_count = DragQueryFileW(hDrop, i, nullptr, 0);
    if (char_count == 0) continue;
    std::wstring wide_path(char_count + 1, L'\0');
    if (DragQueryFileW(hDrop, i, wide_path.data(), char_count + 1) > 0) {
      wide_path.resize(wcslen(wide_path.c_str()));
      std::string utf8 = Utf8FromUtf16(wide_path.c_str());
      if (!utf8.empty()) {
        paths.push_back(std::move(utf8));
      }
    }
  }
  return paths;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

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
  SetupMediaChannel();
  SetupDeviceChannel();

  widget_events_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kWidgetEventsChannel,
          &flutter::StandardMethodCodec::GetInstance());
  desktop_widget_ = std::make_unique<DesktopPhotoWidget>();
  desktop_widget_->Initialize(
      GetHandle(),
      [this](const std::string& action, const std::string& slot_id, bool visible,
             bool always_on_top, const DesktopWidgetPhoto* photo) {
        if (!widget_events_channel_) return;
        flutter::EncodableMap args;
        args[flutter::EncodableValue("action")] =
            flutter::EncodableValue(action);
        args[flutter::EncodableValue("slotId")] =
            flutter::EncodableValue(slot_id);
        args[flutter::EncodableValue("visible")] =
            flutter::EncodableValue(visible);
        args[flutter::EncodableValue("alwaysOnTop")] =
            flutter::EncodableValue(always_on_top);
        if (photo != nullptr) {
          args[flutter::EncodableValue("photoId")] =
              flutter::EncodableValue(photo->id);
          args[flutter::EncodableValue("groupId")] =
              flutter::EncodableValue(photo->group_id);
          args[flutter::EncodableValue("groupName")] =
              flutter::EncodableValue(photo->group_name);
          args[flutter::EncodableValue("title")] =
              flutter::EncodableValue(photo->title);
          args[flutter::EncodableValue("mediaType")] =
              flutter::EncodableValue(photo->media_type);
        } else if (action == "open_settings") {
          args[flutter::EncodableValue("openSettings")] =
              flutter::EncodableValue(true);
        } else if (action == "open_birthdays") {
          args[flutter::EncodableValue("openBirthdays")] =
              flutter::EncodableValue(true);
        }
        widget_events_channel_->InvokeMethod(
            "onDesktopWidgetAction",
            std::make_unique<flutter::EncodableValue>(args));
      });

  HWND flutter_view_hwnd = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(flutter_view_hwnd);
  DragAcceptFiles(GetHandle(), TRUE);
  DragAcceptFiles(flutter_view_hwnd, TRUE);
  SetWindowSubclass(flutter_view_hwnd, DropSubclassProc, kDropSubclassId,
                    reinterpret_cast<DWORD_PTR>(this));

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
  if (desktop_widget_) {
    desktop_widget_->Destroy();
    desktop_widget_.reset();
  }
  if (flutter_controller_ && flutter_controller_->view()) {
    RemoveWindowSubclass(flutter_controller_->view()->GetNativeWindow(),
                         DropSubclassProc, kDropSubclassId);
  }
  media_channel_.reset();
  device_channel_.reset();
  widget_events_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT CALLBACK FlutterWindow::DropSubclassProc(HWND hwnd, UINT message,
                                                 WPARAM wparam, LPARAM lparam,
                                                 UINT_PTR subclass_id,
                                                 DWORD_PTR ref_data) {
  if (message == WM_DROPFILES) {
    auto* self = reinterpret_cast<FlutterWindow*>(ref_data);
    HDROP hDrop = reinterpret_cast<HDROP>(wparam);
    if (self != nullptr) {
      self->HandleDroppedFiles(hDrop);
    }
    DragFinish(hDrop);
    return 0;
  }
  if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, DropSubclassProc, subclass_id);
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}

void FlutterWindow::SetupMediaChannel() {
  media_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kDesktopMediaChannel,
          &flutter::StandardMethodCodec::GetInstance());
  media_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "getClipboardMedia") {
          flutter::EncodableList encoded_paths;
          for (const auto& path : ReadClipboardMediaPaths()) {
            encoded_paths.push_back(flutter::EncodableValue(path));
          }
          result->Success(flutter::EncodableValue(encoded_paths));
        } else if (call.method_name() == "setPasteEnabled") {
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::SetupDeviceChannel() {
  device_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kDeviceChannel,
          &flutter::StandardMethodCodec::GetInstance());
  device_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto& method = call.method_name();
        if (method == "isTablet") {
          result->Success(flutter::EncodableValue(false));
          return;
        }
        if (method == "disableNotifications") {
          result->Success();
          return;
        }
        if (method == "setDesktopWallpaper") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Error("INVALID_ARGS", "Missing wallpaper arguments.");
            return;
          }
          auto path_it = args->find(flutter::EncodableValue("path"));
          if (path_it == args->end()) {
            result->Error("INVALID_ARGS", "Missing wallpaper path.");
            return;
          }
          const auto* raw_path = std::get_if<std::string>(&path_it->second);
          if (raw_path == nullptr || raw_path->empty()) {
            result->Error("INVALID_ARGS", "Empty wallpaper path.");
            return;
          }
          std::string style = "fill";
          auto style_it = args->find(flutter::EncodableValue("style"));
          if (style_it != args->end()) {
            if (const auto* s = std::get_if<std::string>(&style_it->second)) {
              style = *s;
            }
          }
          const bool ok = ApplyWindowsWallpaper(*raw_path, style);
          result->Success(flutter::EncodableValue(ok));
          return;
        }
        if (method == "revealInFileManager") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          auto path_it = args->find(flutter::EncodableValue("path"));
          const auto* raw_path = path_it != args->end()
                                     ? std::get_if<std::string>(&path_it->second)
                                     : nullptr;
          if (raw_path == nullptr || raw_path->empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const std::wstring wide_path = Utf16FromUtf8(*raw_path);
          const DWORD attrs = wide_path.empty()
                                  ? INVALID_FILE_ATTRIBUTES
                                  : GetFileAttributesW(wide_path.c_str());
          if (attrs == INVALID_FILE_ATTRIBUTES) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          HINSTANCE res = nullptr;
          if ((attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
            res = ShellExecuteW(GetHandle(), L"explore", wide_path.c_str(),
                                nullptr, nullptr, SW_SHOWNORMAL);
          } else {
            const std::wstring select_arg = L"/select,\"" + wide_path + L"\"";
            res = ShellExecuteW(GetHandle(), L"open", L"explorer.exe",
                                select_arg.c_str(), nullptr, SW_SHOWNORMAL);
          }
          result->Success(flutter::EncodableValue(
              reinterpret_cast<INT_PTR>(res) > 32));
          return;
        }
        if (method == "copyImageToClipboard") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          std::string raw_path;
          auto path_it = args->find(flutter::EncodableValue("path"));
          if (path_it != args->end()) {
            if (const auto* s = std::get_if<std::string>(&path_it->second)) {
              raw_path = *s;
            }
          }
          std::vector<uint8_t> png_bytes;
          auto bytes_it = args->find(flutter::EncodableValue("pngBytes"));
          if (bytes_it != args->end()) {
            if (const auto* v =
                    std::get_if<std::vector<uint8_t>>(&bytes_it->second)) {
              png_bytes = *v;
            }
          }
          const bool ok = WriteClipboardImage(raw_path, png_bytes);
          result->Success(flutter::EncodableValue(ok));
          return;
        }
        if (method == "printImage") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          auto path_it = args->find(flutter::EncodableValue("path"));
          const auto* raw_path = path_it != args->end()
                                     ? std::get_if<std::string>(&path_it->second)
                                     : nullptr;
          if (raw_path == nullptr || raw_path->empty()) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          std::string clean_path = *raw_path;
          const std::string file_prefix = "file://";
          if (clean_path.rfind(file_prefix, 0) == 0) {
            clean_path = clean_path.substr(file_prefix.size());
          }
          const std::wstring wide_path = Utf16FromUtf8(clean_path);
          const DWORD attrs = wide_path.empty()
                                  ? INVALID_FILE_ATTRIBUTES
                                  : GetFileAttributesW(wide_path.c_str());
          if (attrs == INVALID_FILE_ATTRIBUTES ||
              (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          HINSTANCE res = ShellExecuteW(GetHandle(), L"print",
                                        wide_path.c_str(), nullptr, nullptr,
                                        SW_SHOWNORMAL);
          result->Success(flutter::EncodableValue(
              reinterpret_cast<INT_PTR>(res) > 32));
          return;
        }
        if (method == "updatePhotoWidget") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());

          auto read_string = [](const flutter::EncodableMap& map,
                                const char* key,
                                const std::string& fallback = "") {
            auto it = map.find(flutter::EncodableValue(key));
            if (it == map.end()) return fallback;
            if (const auto* s = std::get_if<std::string>(&it->second)) {
              return *s;
            }
            return fallback;
          };
          auto read_bool = [](const flutter::EncodableMap& map,
                              const char* key, bool fallback) {
            auto it = map.find(flutter::EncodableValue(key));
            if (it == map.end()) return fallback;
            if (const auto* b = std::get_if<bool>(&it->second)) return *b;
            return fallback;
          };
          auto read_int = [](const flutter::EncodableMap& map,
                             const char* key, int fallback) {
            auto it = map.find(flutter::EncodableValue(key));
            if (it == map.end()) return fallback;
            if (const auto* v = std::get_if<int32_t>(&it->second)) {
              return static_cast<int>(*v);
            }
            if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
              return static_cast<int>(*v64);
            }
            return fallback;
          };
          auto read_double = [](const flutter::EncodableMap& map,
                                const char* key, double fallback) {
            auto it = map.find(flutter::EncodableValue(key));
            if (it == map.end()) return fallback;
            if (const auto* d = std::get_if<double>(&it->second)) {
              return *d;
            }
            if (const auto* v = std::get_if<int32_t>(&it->second)) {
              return static_cast<double>(*v);
            }
            if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
              return static_cast<double>(*v64);
            }
            return fallback;
          };
          auto parse_photos = [&](const flutter::EncodableMap& source) {
            std::vector<DesktopWidgetPhoto> out;
            auto photos_it = source.find(flutter::EncodableValue("photos"));
            if (photos_it == source.end()) return out;
            if (const auto* list =
                    std::get_if<flutter::EncodableList>(&photos_it->second)) {
              for (const auto& entry : *list) {
                if (const auto* pmap =
                        std::get_if<flutter::EncodableMap>(&entry)) {
                  DesktopWidgetPhoto item;
                  item.id = read_string(*pmap, "id");
                  item.path = read_string(*pmap, "path");
                  item.media_type = read_string(*pmap, "mediaType", "image");
                  item.title = read_string(*pmap, "title");
                  item.subtitle = read_string(*pmap, "subtitle");
                  item.group_id = read_string(*pmap, "groupId");
                  item.group_name = read_string(*pmap, "groupName");
                  if (!item.path.empty()) {
                    out.push_back(std::move(item));
                  }
                }
              }
            }
            return out;
          };
          auto parse_birthdays = [&](const flutter::EncodableMap& source) {
            std::vector<DesktopWidgetBirthdayItem> out;
            auto b_it = source.find(flutter::EncodableValue("birthdays"));
            if (b_it == source.end()) return out;
            if (const auto* list =
                    std::get_if<flutter::EncodableList>(&b_it->second)) {
              for (const auto& entry : *list) {
                if (const auto* bmap =
                        std::get_if<flutter::EncodableMap>(&entry)) {
                  DesktopWidgetBirthdayItem item;
                  item.id = read_string(*bmap, "id");
                  item.celebrant_name = read_string(*bmap, "celebrantName");
                  item.title = read_string(*bmap, "title");
                  item.month = read_int(*bmap, "month", 1);
                  item.day = read_int(*bmap, "day", 1);
                  item.year = read_int(*bmap, "year", 2026);
                  item.is_recurring = read_bool(*bmap, "isRecurring", true);
                  item.days_until = read_int(*bmap, "daysUntil", 0);
                  item.group_id = read_string(*bmap, "groupId");
                  item.group_name = read_string(*bmap, "groupName");
                  item.avatar_path = read_string(*bmap, "avatarPath");
                  if (!item.id.empty() || !item.celebrant_name.empty()) {
                    out.push_back(std::move(item));
                  }
                }
              }
            }
            return out;
          };

          if (desktop_widget_ && args != nullptr) {
            auto slots_it = args->find(flutter::EncodableValue("slots"));
            const auto* slots_list =
                slots_it != args->end()
                    ? std::get_if<flutter::EncodableList>(&slots_it->second)
                    : nullptr;
            if (slots_list != nullptr && !slots_list->empty()) {
              std::vector<DesktopWidgetSlotData> parsed_slots;
              for (const auto& raw_slot : *slots_list) {
                if (const auto* smap =
                        std::get_if<flutter::EncodableMap>(&raw_slot)) {
                  DesktopWidgetSlotData slot;
                  slot.slot_id = read_string(*smap, "slotId", "default");
                  slot.name = read_string(*smap, "name", "Widget");
                  slot.kind = read_string(*smap, "kind", "media");
                  slot.photos = parse_photos(*smap);
                  slot.birthdays = parse_birthdays(*smap);
                  slot.show_upcoming_list =
                      read_bool(*smap, "showUpcomingList", true);
                  slot.current_index = read_int(*smap, "currentIndex", 0);
                  slot.show_title = read_bool(*smap, "showTitle", true);
                  slot.show_counter = read_bool(*smap, "showCounter", true);
                  slot.show_controls = read_bool(*smap, "showControls", true);
                  slot.show_video_badge = read_bool(*smap, "showVideoBadge", true);
                  slot.source_label =
                      read_string(*smap, "sourceLabel", "Worship Chat");
                  slot.theme_preset =
                      read_string(*smap, "themePreset", "obsidian");
                  slot.accent_color_hex =
                      read_string(*smap, "accentColorHex", "#FFFF2D78");
                  slot.fit_mode = read_string(*smap, "fitMode", "cover");
                  slot.corner_radius = read_double(*smap, "cornerRadius", 20.0);
                  slot.border_width = read_double(*smap, "borderWidth", 1.2);
                  slot.background_opacity =
                      read_double(*smap, "backgroundOpacity", 1.0);
                  slot.frame_width = read_double(*smap, "frameWidth", 260.0);
                  slot.frame_height = read_double(*smap, "frameHeight", 320.0);
                  const std::string default_tap =
                      slot.kind == "birthday"
                          ? "open_birthdays"
                          : (slot.kind == "photo" ? "open_settings"
                                                  : "open_gallery");
                  std::string raw_tap =
                      read_string(*smap, "tapAction", default_tap);
                  if (slot.kind == "photo" &&
                      (raw_tap == "open_gallery" ||
                       raw_tap == "open_birthdays")) {
                    raw_tap = "open_settings";
                  }
                  slot.tap_action = raw_tap;
                  slot.desktop_visible =
                      read_bool(*smap, "desktopWidgetVisible", false);
                  slot.always_on_top =
                      read_bool(*smap, "desktopAlwaysOnTop", true);
                  parsed_slots.push_back(std::move(slot));
                }
              }
              const std::string selected_slot_id =
                  read_string(*args, "selectedSlotId", "default");
              desktop_widget_->UpdateMultiConfig(std::move(parsed_slots),
                                                 selected_slot_id);
            } else {
              desktop_widget_->UpdateConfig(
                  parse_photos(*args), read_int(*args, "currentIndex", 0),
                  read_bool(*args, "showTitle", true),
                  read_string(*args, "sourceLabel", "Worship Chat"),
                  read_bool(*args, "desktopWidgetVisible", false),
                  read_bool(*args, "desktopAlwaysOnTop", true));
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "setDesktopWidgetOptions") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          std::string slot_id;
          bool has_visible = false;
          bool visible = false;
          bool has_pin = false;
          bool always_on_top = true;
          if (args != nullptr) {
            auto sid_it = args->find(flutter::EncodableValue("slotId"));
            if (sid_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&sid_it->second)) {
                slot_id = *s;
              }
            }
            auto vis_it = args->find(flutter::EncodableValue("visible"));
            if (vis_it != args->end()) {
              if (const auto* b = std::get_if<bool>(&vis_it->second)) {
                has_visible = true;
                visible = *b;
              }
            }
            auto pin_it = args->find(flutter::EncodableValue("alwaysOnTop"));
            if (pin_it != args->end()) {
              if (const auto* b = std::get_if<bool>(&pin_it->second)) {
                has_pin = true;
                always_on_top = *b;
              }
            }
          }
          if (desktop_widget_) {
            desktop_widget_->SetOptions(slot_id, has_visible, visible, has_pin,
                                        always_on_top);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "getPhotoWidgetInfo") {
          if (desktop_widget_) {
            result->Success(
                flutter::EncodableValue(desktop_widget_->GetStatusSnapshot()));
          } else {
            result->Success(flutter::EncodableValue(flutter::EncodableMap()));
          }
          return;
        }
        if (method == "requestPinPhotoWidget" ||
            method == "requestPinVideoWidget" ||
            method == "requestPinBirthdayWidget") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          std::string slot_id;
          if (args != nullptr) {
            auto sid_it = args->find(flutter::EncodableValue("slotId"));
            if (sid_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&sid_it->second)) {
                slot_id = *s;
              }
            }
          }
          if (desktop_widget_) {
            desktop_widget_->SetOptions(slot_id, true, true, false, true);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "extractVideoThumbnail") {
          result->Success(flutter::EncodableValue());
          return;
        }
        if (method == "consumePendingWidgetLaunch") {
          result->Success(flutter::EncodableValue());
          return;
        }
        result->NotImplemented();
      });
}

void FlutterWindow::HandleDroppedFiles(HDROP hDrop) {
  if (!media_channel_) return;
  const auto paths = ExtractDropPaths(hDrop);
  if (paths.empty()) return;

  flutter::EncodableList encoded_paths;
  for (const auto& path : paths) {
    encoded_paths.push_back(flutter::EncodableValue(path));
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("paths")] =
      flutter::EncodableValue(encoded_paths);
  media_channel_->InvokeMethod(
      "onFilesDropped", std::make_unique<flutter::EncodableValue>(args));
}

std::string FlutterWindow::WriteTempBytes(const void* data, size_t size,
                                          const std::wstring& extension) {
  static std::atomic<uint64_t> counter{0};
  wchar_t temp_dir[MAX_PATH] = {0};
  DWORD dir_len = GetTempPathW(MAX_PATH, temp_dir);
  if (dir_len == 0 || dir_len >= MAX_PATH) return {};

  std::wstring intake_dir(temp_dir);
  intake_dir += L"worship_chat_intake";
  CreateDirectoryW(intake_dir.c_str(), nullptr);

  const uint64_t seq = ++counter;
  std::wstring file_path = intake_dir + L"\\media_" +
                           std::to_wstring(GetTickCount64()) + L"_" +
                           std::to_wstring(seq) + extension;

  HANDLE hFile = CreateFileW(file_path.c_str(), GENERIC_WRITE, 0, nullptr,
                             CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (hFile == INVALID_HANDLE_VALUE) return {};

  const auto* byte_ptr = static_cast<const uint8_t*>(data);
  size_t remaining = size;
  bool ok = true;
  while (remaining > 0) {
    const DWORD chunk = static_cast<DWORD>(
        (std::min)(remaining, static_cast<size_t>(1024 * 1024)));
    DWORD written = 0;
    if (!WriteFile(hFile, byte_ptr, chunk, &written, nullptr) ||
        written != chunk) {
      ok = false;
      break;
    }
    byte_ptr += chunk;
    remaining -= chunk;
  }
  CloseHandle(hFile);
  if (!ok) return {};
  return Utf8FromUtf16(file_path.c_str());
}

std::vector<std::string> FlutterWindow::ReadClipboardMediaPaths() {
  std::vector<std::string> results;
  if (!OpenClipboard(GetHandle())) {
    return results;
  }

  struct ClipboardCloser {
    ~ClipboardCloser() { CloseClipboard(); }
  } closer;

  // 1. Files copied from File Explorer (images and videos)
  if (IsClipboardFormatAvailable(CF_HDROP)) {
    HANDLE hData = GetClipboardData(CF_HDROP);
    if (hData != nullptr) {
      HDROP hDrop = static_cast<HDROP>(GlobalLock(hData));
      if (hDrop != nullptr) {
        results = ExtractDropPaths(hDrop);
        GlobalUnlock(hData);
        if (!results.empty()) {
          return results;
        }
      }
    }
  }

  // 2. Direct PNG image stream (Edge/Chrome Copy Image, Snipping Tool)
  static const UINT png_format = RegisterClipboardFormatW(L"PNG");
  if (png_format != 0 && IsClipboardFormatAvailable(png_format)) {
    HANDLE hData = GetClipboardData(png_format);
    if (hData != nullptr) {
      const SIZE_T size = GlobalSize(hData);
      const void* ptr = GlobalLock(hData);
      if (ptr != nullptr && size > 0) {
        const std::string saved =
            WriteTempBytes(ptr, static_cast<size_t>(size), L".png");
        if (!saved.empty()) {
          results.push_back(saved);
        }
      }
      if (ptr != nullptr) {
        GlobalUnlock(hData);
      }
      if (!results.empty()) {
        return results;
      }
    }
  }

  // 3. Fallback DIB bitmap wrapped with BITMAPFILEHEADER (.bmp -> converted to .png in Dart)
  if (IsClipboardFormatAvailable(CF_DIB)) {
    HANDLE hData = GetClipboardData(CF_DIB);
    if (hData != nullptr) {
      const SIZE_T dib_size = GlobalSize(hData);
      const void* ptr = GlobalLock(hData);
      if (ptr != nullptr && dib_size >= sizeof(BITMAPINFOHEADER)) {
        const auto* bih = reinterpret_cast<const BITMAPINFOHEADER*>(ptr);
        DWORD color_table_size = 0;
        if (bih->biClrUsed > 0) {
          color_table_size = bih->biClrUsed * sizeof(RGBQUAD);
        } else if (bih->biBitCount <= 8) {
          color_table_size = (1u << bih->biBitCount) * sizeof(RGBQUAD);
        } else if (bih->biCompression == BI_BITFIELDS &&
                   bih->biSize == sizeof(BITMAPINFOHEADER)) {
          color_table_size = 3 * sizeof(DWORD);
        }

        BITMAPFILEHEADER bfh{};
        bfh.bfType = 0x4D42;  // 'BM'
        const DWORD total_size =
            static_cast<DWORD>(sizeof(BITMAPFILEHEADER) + dib_size);
        DWORD off_bits = static_cast<DWORD>(
            sizeof(BITMAPFILEHEADER) + bih->biSize + color_table_size);
        if (off_bits > total_size) {
          off_bits = sizeof(BITMAPFILEHEADER) + bih->biSize;
        }
        bfh.bfSize = total_size;
        bfh.bfOffBits = off_bits;

        std::vector<uint8_t> bmp_buffer(total_size);
        std::memcpy(bmp_buffer.data(), &bfh, sizeof(BITMAPFILEHEADER));
        std::memcpy(bmp_buffer.data() + sizeof(BITMAPFILEHEADER), ptr,
                    static_cast<size_t>(dib_size));

        const std::string saved =
            WriteTempBytes(bmp_buffer.data(), bmp_buffer.size(), L".bmp");
        if (!saved.empty()) {
          results.push_back(saved);
        }
      }
      if (ptr != nullptr) {
        GlobalUnlock(hData);
      }
    }
  }

  return results;
}

bool FlutterWindow::WriteClipboardImage(
    const std::string& utf8_path,
    const std::vector<uint8_t>& png_bytes) {
  if (!OpenClipboard(GetHandle())) {
    return false;
  }
  struct ClipboardCloser {
    ~ClipboardCloser() { CloseClipboard(); }
  } closer;

  EmptyClipboard();
  bool wrote_any = false;

  if (!png_bytes.empty()) {
    static const UINT png_format = RegisterClipboardFormatW(L"PNG");
    if (png_format != 0) {
      HGLOBAL hMem = GlobalAlloc(GMEM_MOVEABLE, png_bytes.size());
      if (hMem != nullptr) {
        void* dst = GlobalLock(hMem);
        if (dst != nullptr) {
          std::memcpy(dst, png_bytes.data(), png_bytes.size());
          GlobalUnlock(hMem);
          if (SetClipboardData(png_format, hMem) != nullptr) {
            wrote_any = true;
            hMem = nullptr;
          }
        }
        if (hMem != nullptr) {
          GlobalFree(hMem);
        }
      }
    }
  }

  const std::wstring wide_path = Utf16FromUtf8(utf8_path);
  if (!wide_path.empty() &&
      GetFileAttributesW(wide_path.c_str()) != INVALID_FILE_ATTRIBUTES) {
    const size_t path_bytes = (wide_path.size() + 2) * sizeof(wchar_t);
    const size_t total_bytes = sizeof(DROPFILES) + path_bytes;
    HGLOBAL hDrop = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, total_bytes);
    if (hDrop != nullptr) {
      void* mem = GlobalLock(hDrop);
      if (mem != nullptr) {
        auto* df = reinterpret_cast<DROPFILES*>(mem);
        df->pFiles = sizeof(DROPFILES);
        df->fWide = TRUE;
        wchar_t* dst_path = reinterpret_cast<wchar_t*>(
            reinterpret_cast<uint8_t*>(mem) + sizeof(DROPFILES));
        std::memcpy(dst_path, wide_path.c_str(),
                    wide_path.size() * sizeof(wchar_t));
        GlobalUnlock(hDrop);
        if (SetClipboardData(CF_HDROP, hDrop) != nullptr) {
          wrote_any = true;
          hDrop = nullptr;
        }
      }
      if (hDrop != nullptr) {
        GlobalFree(hDrop);
      }
    }
  }

  return wrote_any;
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_DROPFILES: {
      HDROP hDrop = reinterpret_cast<HDROP>(wparam);
      HandleDroppedFiles(hDrop);
      DragFinish(hDrop);
      return 0;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

#ifndef RUNNER_DESKTOP_PHOTO_WIDGET_H_
#define RUNNER_DESKTOP_PHOTO_WIDGET_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <string>
#include <vector>

struct DesktopWidgetPhoto {
  std::string id;
  std::string path;
  std::string title;
  std::string subtitle;
  std::string group_id;
  std::string group_name;
};

// Native Windows borderless Floating Desktop Photo Widget + System Tray
// quick controller synchronized with Flutter via MethodChannel.
class DesktopPhotoWidget {
 public:
  using ActionCallback = std::function<void(const std::string& action,
                                            const DesktopWidgetPhoto* photo)>;

  DesktopPhotoWidget() = default;
  ~DesktopPhotoWidget();

  void Initialize(HWND host_window, ActionCallback on_action);
  void Destroy();

  void UpdateConfig(std::vector<DesktopWidgetPhoto> photos, int current_index,
                    bool show_title, const std::string& source_label,
                    bool desktop_visible, bool always_on_top);
  void SetOptions(bool has_visible, bool visible, bool has_pin,
                  bool always_on_top);

  bool is_frame_visible() const { return desktop_visible_; }
  bool is_always_on_top() const { return always_on_top_; }

  flutter::EncodableMap GetStatusSnapshot() const;

 private:
  static LRESULT CALLBACK WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                  LPARAM lparam) noexcept;
  LRESULT HandleMessage(HWND hwnd, UINT message, WPARAM wparam,
                        LPARAM lparam) noexcept;

  void EnsureWindowCreated();
  void RegisterTrayIcon();
  void UnregisterTrayIcon();
  void UpdateTrayTooltip();
  void ShowTrayContextMenu();

  void RefreshWindowVisibility();
  void RebuildCachedSurface();
  void PaintWindow(HDC hdc);
  void SaveWindowPosition();
  bool LoadSavedPosition(int* out_x, int* out_y) const;

  const DesktopWidgetPhoto* ActivePhoto() const;
  int HitTestButton(POINT pt) const;

  HWND host_window_ = nullptr;
  HWND widget_hwnd_ = nullptr;
  ActionCallback on_action_;
  bool tray_added_ = false;

  std::vector<DesktopWidgetPhoto> photos_;
  int current_index_ = 0;
  bool show_title_ = true;
  std::string source_label_ = "Worship Chat";
  bool desktop_visible_ = false;
  bool always_on_top_ = true;

  HBITMAP cached_surface_ = nullptr;
  int width_ = 260;
  int height_ = 320;

  RECT prev_rect_{};
  RECT shuffle_rect_{};
  RECT next_rect_{};
  RECT pin_rect_{};
  RECT close_rect_{};

  bool is_dragging_ = false;
  bool has_dragged_ = false;
  int down_button_id_ = 0;
  POINT drag_start_cursor_{};
  POINT drag_start_origin_{};
};

#endif  // RUNNER_DESKTOP_PHOTO_WIDGET_H_

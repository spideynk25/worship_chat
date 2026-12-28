#ifndef RUNNER_DESKTOP_PHOTO_WIDGET_H_
#define RUNNER_DESKTOP_PHOTO_WIDGET_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <memory>
#include <string>
#include <vector>

struct DesktopWidgetPhoto {
  std::string id;
  std::string path;
  std::string media_type = "image";
  std::string title;
  std::string subtitle;
  std::string group_id;
  std::string group_name;
};

struct DesktopWidgetBirthdayItem {
  std::string id;
  std::string celebrant_name;
  std::string title;
  int month = 1;
  int day = 1;
  int year = 2026;
  bool is_recurring = true;
  int days_until = 0;
  std::string group_id;
  std::string group_name;
  std::string avatar_path;
};

struct DesktopWidgetSlotData {
  std::string slot_id = "default";
  std::string name = "Widget 1";
  std::string kind = "media";
  std::vector<DesktopWidgetPhoto> photos;
  std::vector<DesktopWidgetBirthdayItem> birthdays;
  bool show_upcoming_list = true;
  int current_index = 0;
  bool show_title = true;
  bool show_counter = true;
  bool show_controls = true;
  bool show_video_badge = true;
  std::string source_label = "Worship Chat";
  std::string theme_preset = "obsidian";
  std::string accent_color_hex = "#FFFF2D78";
  std::string fit_mode = "cover";
  double corner_radius = 20.0;
  double border_width = 1.2;
  double background_opacity = 1.0;
  double frame_width = 260.0;
  double frame_height = 320.0;
  std::string tap_action = "open_settings";
  bool desktop_visible = false;
  bool always_on_top = true;

  bool IsBirthday() const { return kind == "birthday"; }
  int ItemCount() const {
    return IsBirthday() ? static_cast<int>(birthdays.size())
                        : static_cast<int>(photos.size());
  }
  int FrameWidthPx() const {
    const int w = static_cast<int>(frame_width);
    return w < 160 ? 160 : (w > 560 ? 560 : w);
  }
  int FrameHeightPx() const {
    const int h = static_cast<int>(frame_height);
    return h < 160 ? 160 : (h > 560 ? 560 : h);
  }
};

// Native Windows borderless Floating Desktop Photo Widgets + System Tray
// quick controller synchronized with Flutter via MethodChannel.
class DesktopPhotoWidget {
 public:
  using ActionCallback = std::function<void(
      const std::string& action, const std::string& slot_id, bool visible,
      bool always_on_top, const DesktopWidgetPhoto* photo)>;

  DesktopPhotoWidget() = default;
  ~DesktopPhotoWidget();

  void Initialize(HWND host_window, ActionCallback on_action);
  void Destroy();

  void UpdateConfig(std::vector<DesktopWidgetPhoto> photos, int current_index,
                    bool show_title, const std::string& source_label,
                    bool desktop_visible, bool always_on_top);
  void UpdateMultiConfig(std::vector<DesktopWidgetSlotData> slots,
                         const std::string& selected_slot_id);
  void SetOptions(const std::string& slot_id, bool has_visible, bool visible,
                  bool has_pin, bool always_on_top);

  bool is_frame_visible() const;
  bool is_always_on_top() const;

  flutter::EncodableMap GetStatusSnapshot() const;

 private:
  struct SlotWindow;

  static LRESULT CALLBACK TrayWndProc(HWND hwnd, UINT message, WPARAM wparam,
                                      LPARAM lparam) noexcept;
  static LRESULT CALLBACK SlotWndProc(HWND hwnd, UINT message, WPARAM wparam,
                                      LPARAM lparam) noexcept;

  LRESULT HandleTrayMessage(HWND hwnd, UINT message, WPARAM wparam,
                            LPARAM lparam) noexcept;
  LRESULT HandleSlotMessage(SlotWindow* slot, HWND hwnd, UINT message,
                            WPARAM wparam, LPARAM lparam) noexcept;

  void EnsureTrayWindowCreated();
  void EnsureSlotWindowCreated(SlotWindow* slot, int slot_index);
  void DestroySlotWindow(SlotWindow* slot);
  void RegisterTrayIcon();
  void UnregisterTrayIcon();
  void UpdateTrayTooltip();
  void ShowTrayContextMenu(const std::string& target_slot_id = "");

  void RefreshSlotVisibility(SlotWindow* slot);
  void SyncSlotGeometry(SlotWindow* slot);
  void RebuildSlotSurface(SlotWindow* slot);
  void PaintSlotWindow(SlotWindow* slot, HDC hdc);
  void SaveSlotPosition(const SlotWindow* slot);
  bool LoadSavedSlotPosition(const std::string& slot_id, int* out_x,
                             int* out_y) const;

  SlotWindow* FindSlot(const std::string& slot_id);
  const SlotWindow* FindSlotConst(const std::string& slot_id) const;
  SlotWindow* SelectedSlot();
  const SlotWindow* SelectedSlotConst() const;
  const DesktopWidgetPhoto* ActivePhoto(const SlotWindow* slot) const;
  std::vector<const DesktopWidgetBirthdayItem*> TodayBirthdays(
      const SlotWindow* slot) const;
  const DesktopWidgetBirthdayItem* ActiveBirthday(const SlotWindow* slot) const;
  void DispatchSlotAction(const SlotWindow* slot, const std::string& action) const;
  int HitTestButton(const SlotWindow* slot, POINT pt) const;

  HWND host_window_ = nullptr;
  HWND tray_hwnd_ = nullptr;
  ActionCallback on_action_;
  bool tray_added_ = false;

  std::vector<std::unique_ptr<SlotWindow>> slots_;
  std::string selected_slot_id_ = "default";
  std::string menu_target_slot_id_ = "default";

  int width_ = 260;
  int height_ = 320;
};

#endif  // RUNNER_DESKTOP_PHOTO_WIDGET_H_

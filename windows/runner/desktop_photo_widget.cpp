#include "desktop_photo_widget.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <wincodec.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <ctime>

#include "resource.h"

namespace {

constexpr UINT kTrayCallbackMsg = WM_APP + 201;
constexpr UINT kTrayIconId = 1;
constexpr const wchar_t kTrayClassName[] = L"WorshipChatDesktopTrayClass";
constexpr const wchar_t kWidgetClassName[] = L"WorshipChatDesktopWidgetClass";
constexpr const wchar_t kRegSubKey[] = L"Software\\WorshipChat\\DesktopWidget";

constexpr int kBtnNone = 0;
constexpr int kBtnPrev = 1;
constexpr int kBtnShuffle = 2;
constexpr int kBtnNext = 3;
constexpr int kBtnPin = 4;
constexpr int kBtnClose = 5;

constexpr UINT_PTR kMenuToggleFrame = 3001;
constexpr UINT_PTR kMenuNext = 3002;
constexpr UINT_PTR kMenuPrev = 3003;
constexpr UINT_PTR kMenuShuffle = 3004;
constexpr UINT_PTR kMenuPinTop = 3005;
constexpr UINT_PTR kMenuOpenGallery = 3006;
constexpr UINT_PTR kMenuOpenApp = 3007;
constexpr UINT_PTR kMenuSlotToggleBase = 3100;

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif

std::wstring ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  const int len = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return {};
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

COLORREF ParseAccentColorRef(const std::string& raw, COLORREF fallback) {
  std::string clean;
  for (char c : raw) {
    if (c != '#' && c != ' ') clean.push_back(c);
  }
  if (clean.size() == 8) clean = clean.substr(2);
  if (clean.size() != 6) return fallback;
  try {
    const unsigned long val = std::stoul(clean, nullptr, 16);
    const BYTE r = static_cast<BYTE>((val >> 16) & 0xFF);
    const BYTE g = static_cast<BYTE>((val >> 8) & 0xFF);
    const BYTE b = static_cast<BYTE>(val & 0xFF);
    return RGB(r, g, b);
  } catch (...) {
    return fallback;
  }
}

COLORREF ThemeBgColorRef(const std::string& preset) {
  if (preset == "gold") return RGB(32, 24, 14);
  if (preset == "rose") return RGB(37, 17, 32);
  if (preset == "glass") return RGB(24, 22, 42);
  if (preset == "minimal") return RGB(13, 13, 20);
  return RGB(22, 20, 38);
}

HBITMAP DecodeAspectFillBitmapWic(const std::wstring& path, int target_w,
                                    int target_h, bool fit_contain = false,
                                    COLORREF bg_color = RGB(22, 20, 38)) {
  if (path.empty() || target_w <= 0 || target_h <= 0) return nullptr;

  IWICImagingFactory* factory = nullptr;
  HRESULT hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                                CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory));
  if (FAILED(hr) || factory == nullptr) return nullptr;

  IWICBitmapDecoder* decoder = nullptr;
  hr = factory->CreateDecoderFromFilename(path.c_str(), nullptr, GENERIC_READ,
                                          WICDecodeMetadataCacheOnDemand,
                                          &decoder);
  if (FAILED(hr) || decoder == nullptr) {
    factory->Release();
    return nullptr;
  }

  IWICBitmapFrameDecode* frame = nullptr;
  hr = decoder->GetFrame(0, &frame);
  if (FAILED(hr) || frame == nullptr) {
    decoder->Release();
    factory->Release();
    return nullptr;
  }

  UINT src_w = 0;
  UINT src_h = 0;
  frame->GetSize(&src_w, &src_h);

  IWICFormatConverter* converter = nullptr;
  hr = factory->CreateFormatConverter(&converter);
  if (SUCCEEDED(hr) && converter != nullptr) {
    hr = converter->Initialize(frame, GUID_WICPixelFormat32bppBGRA,
                               WICBitmapDitherTypeNone, nullptr, 0.0,
                               WICBitmapPaletteTypeCustom);
  }

  if (FAILED(hr) || converter == nullptr || src_w == 0 || src_h == 0) {
    if (converter != nullptr) converter->Release();
    frame->Release();
    decoder->Release();
    factory->Release();
    return nullptr;
  }

  std::vector<uint8_t> src_pixels(static_cast<size_t>(src_w) * src_h * 4);
  const UINT src_stride = src_w * 4;
  hr = converter->CopyPixels(nullptr, src_stride,
                             static_cast<UINT>(src_pixels.size()),
                             src_pixels.data());
  converter->Release();
  frame->Release();
  decoder->Release();
  factory->Release();

  if (FAILED(hr)) return nullptr;

  BITMAPINFO bmi{};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = target_w;
  bmi.bmiHeader.biHeight = -target_h;  // Top-down DIB
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  void* dib_bits = nullptr;
  HDC screen_dc = GetDC(nullptr);
  HBITMAP out_bmp = CreateDIBSection(screen_dc, &bmi, DIB_RGB_COLORS,
                                     &dib_bits, nullptr, 0);
  ReleaseDC(nullptr, screen_dc);
  if (out_bmp == nullptr || dib_bits == nullptr) return nullptr;

  uint8_t* dst = static_cast<uint8_t*>(dib_bits);
  const double scale_x = static_cast<double>(target_w) / static_cast<double>(src_w);
  const double scale_y = static_cast<double>(target_h) / static_cast<double>(src_h);
  const double scale =
      fit_contain ? (std::min)(scale_x, scale_y) : (std::max)(scale_x, scale_y);
  const double scaled_w = static_cast<double>(src_w) * scale;
  const double scaled_h = static_cast<double>(src_h) * scale;
  const double offset_x = (scaled_w - static_cast<double>(target_w)) * 0.5;
  const double offset_y = (scaled_h - static_cast<double>(target_h)) * 0.5;
  const BYTE bg_r = GetRValue(bg_color);
  const BYTE bg_g = GetGValue(bg_color);
  const BYTE bg_b = GetBValue(bg_color);

  const int scrim_top = target_h - 92;

  for (int y = 0; y < target_h; ++y) {
    const double raw_sy = (static_cast<double>(y) + offset_y) / scale;

    // Dark obsidian gradient fade at bottom of card for legibility.
    double scrim_alpha = 0.0;
    if (y >= scrim_top) {
      const double t =
          static_cast<double>(y - scrim_top) / static_cast<double>(target_h - scrim_top);
      scrim_alpha = (std::min)(0.88, t * 0.88);
    }
    const double inv_alpha = 1.0 - scrim_alpha;

    for (int x = 0; x < target_w; ++x) {
      const double raw_sx = (static_cast<double>(x) + offset_x) / scale;
      uint8_t pr = bg_r;
      uint8_t pg = bg_g;
      uint8_t pb = bg_b;
      if (!fit_contain || (raw_sx >= 0.0 && raw_sx < src_w && raw_sy >= 0.0 && raw_sy < src_h)) {
        const int sy = (std::max)(0, (std::min)(static_cast<int>(src_h) - 1, static_cast<int>(raw_sy)));
        const int sx = (std::max)(0, (std::min)(static_cast<int>(src_w) - 1, static_cast<int>(raw_sx)));
        const size_t src_idx =
            (static_cast<size_t>(sy) * src_w + static_cast<size_t>(sx)) * 4;
        pb = src_pixels[src_idx + 0];
        pg = src_pixels[src_idx + 1];
        pr = src_pixels[src_idx + 2];
      }
      const size_t dst_idx =
          (static_cast<size_t>(y) * static_cast<size_t>(target_w) +
           static_cast<size_t>(x)) *
          4;

      const uint8_t b = static_cast<uint8_t>(pb * inv_alpha + 23.0 * scrim_alpha);
      const uint8_t g = static_cast<uint8_t>(pg * inv_alpha + 14.0 * scrim_alpha);
      const uint8_t r = static_cast<uint8_t>(pr * inv_alpha + 15.0 * scrim_alpha);

      dst[dst_idx + 0] = b;
      dst[dst_idx + 1] = g;
      dst[dst_idx + 2] = r;
      dst[dst_idx + 3] = 255;
    }
  }

  return out_bmp;
}

void DrawCircleButton(HDC hdc, const RECT& r, COLORREF border_color) {
  HBRUSH fill = CreateSolidBrush(RGB(22, 20, 38));
  HPEN pen = CreatePen(PS_SOLID, 1, border_color);
  HGDIOBJ old_brush = SelectObject(hdc, fill);
  HGDIOBJ old_pen = SelectObject(hdc, pen);
  Ellipse(hdc, r.left, r.top, r.right, r.bottom);
  SelectObject(hdc, old_brush);
  SelectObject(hdc, old_pen);
  DeleteObject(fill);
  DeleteObject(pen);
}

void DrawGlyphText(HDC hdc, const RECT& r, const wchar_t* text, COLORREF color,
                   int size_px, bool bold) {
  HFONT font = CreateFontW(
      -size_px, 0, 0, 0, bold ? FW_BOLD : FW_NORMAL, FALSE, FALSE, FALSE,
      DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
  HGDIOBJ old_font = SelectObject(hdc, font);
  SetBkMode(hdc, TRANSPARENT);
  SetTextColor(hdc, color);
  RECT mutable_rect = r;
  DrawTextW(hdc, text, -1, &mutable_rect,
            DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
  SelectObject(hdc, old_font);
  DeleteObject(font);
}

int ComputeBirthdayDaysUntil(int month, int day, int year, bool is_recurring) {
  std::time_t now_t = std::time(nullptr);
  std::tm local_now{};
  localtime_s(&local_now, &now_t);
  local_now.tm_hour = 0;
  local_now.tm_min = 0;
  local_now.tm_sec = 0;
  std::time_t today_t = std::mktime(&local_now);

  std::tm target = local_now;
  target.tm_year =
      (!is_recurring && year > 1900) ? (year - 1900) : local_now.tm_year;
  target.tm_mon = (std::max)(0, (std::min)(11, month - 1));
  target.tm_mday = (std::max)(1, (std::min)(31, day));
  target.tm_isdst = -1;
  std::time_t target_t = std::mktime(&target);
  if (is_recurring && target_t < today_t) {
    target.tm_year += 1;
    target.tm_isdst = -1;
    target_t = std::mktime(&target);
  }
  const double diff_sec = std::difftime(target_t, today_t);
  return static_cast<int>(diff_sec / 86400.0 + (diff_sec >= 0 ? 0.5 : -0.5));
}

std::string FormatMonthDay(int month, int day) {
  static const char* kMonths[] = {"Jan", "Feb", "Mar", "Apr", "May", "Jun",
                                  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};
  const int idx = (std::max)(0, (std::min)(11, month - 1));
  return std::string(kMonths[idx]) + " " + std::to_string(day);
}

}  // namespace

struct DesktopPhotoWidget::SlotWindow {
  DesktopPhotoWidget* owner = nullptr;
  DesktopWidgetSlotData data;
  HWND widget_hwnd = nullptr;
  HBITMAP cached_surface = nullptr;

  RECT prev_rect{};
  RECT shuffle_rect{};
  RECT next_rect{};
  RECT pin_rect{};
  RECT close_rect{};

  bool is_dragging = false;
  bool has_dragged = false;
  int down_button_id = 0;
  POINT drag_start_cursor{};
  POINT drag_start_origin{};
};

DesktopPhotoWidget::~DesktopPhotoWidget() { Destroy(); }

void DesktopPhotoWidget::Initialize(HWND host_window,
                                    ActionCallback on_action) {
  host_window_ = host_window;
  on_action_ = std::move(on_action);
  EnsureTrayWindowCreated();
  RegisterTrayIcon();
  if (slots_.empty()) {
    auto def = std::make_unique<SlotWindow>();
    def->owner = this;
    slots_.push_back(std::move(def));
  }
}

void DesktopPhotoWidget::Destroy() {
  UnregisterTrayIcon();
  for (auto& slot : slots_) {
    DestroySlotWindow(slot.get());
  }
  slots_.clear();
  if (tray_hwnd_ != nullptr) {
    DestroyWindow(tray_hwnd_);
    tray_hwnd_ = nullptr;
  }
}

void DesktopPhotoWidget::DestroySlotWindow(SlotWindow* slot) {
  if (slot == nullptr) return;
  if (slot->cached_surface != nullptr) {
    DeleteObject(slot->cached_surface);
    slot->cached_surface = nullptr;
  }
  if (slot->widget_hwnd != nullptr) {
    DestroyWindow(slot->widget_hwnd);
    slot->widget_hwnd = nullptr;
  }
}

void DesktopPhotoWidget::EnsureTrayWindowCreated() {
  if (tray_hwnd_ != nullptr) return;
  static bool tray_class_registered = false;
  HINSTANCE instance = GetModuleHandleW(nullptr);
  if (!tray_class_registered) {
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = TrayWndProc;
    wc.hInstance = instance;
    wc.lpszClassName = kTrayClassName;
    RegisterClassExW(&wc);
    tray_class_registered = true;
  }
  tray_hwnd_ = CreateWindowExW(
      WS_EX_TOOLWINDOW, kTrayClassName, L"WorshipChatTrayWindow", WS_POPUP, 0, 0,
      0, 0, nullptr, nullptr, instance, this);
}

void DesktopPhotoWidget::EnsureSlotWindowCreated(SlotWindow* slot,
                                                 int slot_index) {
  if (slot == nullptr || slot->widget_hwnd != nullptr) return;

  static bool class_registered = false;
  HINSTANCE instance = GetModuleHandleW(nullptr);
  if (!class_registered) {
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = SlotWndProc;
    wc.hInstance = instance;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kWidgetClassName;
    RegisterClassExW(&wc);
    class_registered = true;
  }

  const int w = slot->data.FrameWidthPx();
  const int h = slot->data.FrameHeightPx();
  int pos_x = 120;
  int pos_y = 80;
  if (!LoadSavedSlotPosition(slot->data.slot_id, &pos_x, &pos_y)) {
    RECT work_area{};
    if (SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0)) {
      const int stagger = (slot_index % 5) * 34;
      pos_x = (std::max)(static_cast<int>(work_area.left) + 16,
                         static_cast<int>(work_area.right) - w - 28 -
                             stagger);
      pos_y = (std::min)(static_cast<int>(work_area.bottom) - h - 16,
                         static_cast<int>(work_area.top) + 32 + stagger);
    }
  }

  const std::wstring wtitle = ToWide("Worship Chat \u2022 " + slot->data.name);
  slot->widget_hwnd = CreateWindowExW(
      WS_EX_TOOLWINDOW, kWidgetClassName,
      wtitle.empty() ? L"Worship Chat Widget" : wtitle.c_str(),
      WS_POPUP | WS_CLIPCHILDREN, pos_x, pos_y, w, h, nullptr,
      nullptr, instance, slot);

  if (slot->widget_hwnd != nullptr) {
    const DWORD corner_pref = 2;  // DWMWCP_ROUND on Windows 11
    DwmSetWindowAttribute(slot->widget_hwnd, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &corner_pref, sizeof(corner_pref));
    SyncSlotGeometry(slot);
  }
}

void DesktopPhotoWidget::SyncSlotGeometry(SlotWindow* slot) {
  if (slot == nullptr) return;
  const int w = slot->data.FrameWidthPx();
  const int h = slot->data.FrameHeightPx();
  slot->prev_rect = RECT{w - 94, h - 38, w - 68, h - 12};
  slot->shuffle_rect = RECT{w - 64, h - 38, w - 38, h - 12};
  slot->next_rect = RECT{w - 34, h - 38, w - 8, h - 12};
  slot->pin_rect = RECT{w - 64, 10, w - 38, 36};
  slot->close_rect = RECT{w - 34, 10, w - 8, 36};
  if (slot->widget_hwnd != nullptr) {
    RECT rc{};
    if (GetWindowRect(slot->widget_hwnd, &rc)) {
      const int cur_w = rc.right - rc.left;
      const int cur_h = rc.bottom - rc.top;
      if (cur_w != w || cur_h != h) {
        SetWindowPos(slot->widget_hwnd, nullptr, rc.left, rc.top, w, h,
                     SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      }
    }
  }
}

void DesktopPhotoWidget::RegisterTrayIcon() {
  if (tray_added_ || tray_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = tray_hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kTrayCallbackMsg;
  nid.hIcon = LoadIconW(GetModuleHandleW(nullptr),
                        MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(nid.szTip, L"Worship Chat Desktop Widget");
  if (Shell_NotifyIconW(NIM_ADD, &nid)) {
    tray_added_ = true;
  }
}

void DesktopPhotoWidget::UnregisterTrayIcon() {
  if (!tray_added_ || tray_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = tray_hwnd_;
  nid.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_added_ = false;
}

void DesktopPhotoWidget::UpdateTrayTooltip() {
  if (!tray_added_ || tray_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = tray_hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_TIP;
  const SlotWindow* selected = SelectedSlotConst();
  const DesktopWidgetPhoto* active =
      selected != nullptr ? ActivePhoto(selected) : nullptr;
  std::wstring tip = L"Worship Chat Widget";
  if (selected != nullptr && active != nullptr) {
    const std::string label =
        active->title.empty() ? selected->data.source_label : active->title;
    const std::wstring wlabel = ToWide(selected->data.name + ": " + label);
    if (!wlabel.empty()) {
      tip = L"Worship Chat \u2022 " + wlabel;
    }
  }
  wcsncpy_s(nid.szTip, tip.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &nid);
}

void DesktopPhotoWidget::UpdateConfig(std::vector<DesktopWidgetPhoto> photos,
                                      int current_index, bool show_title,
                                      const std::string& source_label,
                                      bool desktop_visible,
                                      bool always_on_top) {
  DesktopWidgetSlotData slot;
  slot.slot_id = "default";
  slot.name = "Widget 1";
  slot.photos = std::move(photos);
  slot.current_index = current_index;
  slot.show_title = show_title;
  slot.source_label = source_label;
  slot.desktop_visible = desktop_visible;
  slot.always_on_top = always_on_top;
  std::vector<DesktopWidgetSlotData> all;
  all.push_back(std::move(slot));
  UpdateMultiConfig(std::move(all), "default");
}

void DesktopPhotoWidget::UpdateMultiConfig(
    std::vector<DesktopWidgetSlotData> slots,
    const std::string& selected_slot_id) {
  if (slots.empty()) {
    DesktopWidgetSlotData fallback;
    fallback.slot_id = "default";
    fallback.name = "Widget 1";
    slots.push_back(std::move(fallback));
  }

  std::vector<std::unique_ptr<SlotWindow>> updated;
  for (size_t i = 0; i < slots.size(); ++i) {
    auto& incoming = slots[i];
    if (incoming.slot_id.empty()) {
      incoming.slot_id =
          (i == 0) ? "default" : ("slot_" + std::to_string(i + 1));
    }
    if (incoming.name.empty()) {
      incoming.name = "Widget " + std::to_string(i + 1);
    }
    if (incoming.source_label.empty()) {
      incoming.source_label = "Worship Chat";
    }

    std::vector<DesktopWidgetPhoto> valid_photos;
    for (auto& item : incoming.photos) {
      if (item.path.empty()) continue;
      const DWORD attrs = GetFileAttributesW(ToWide(item.path).c_str());
      if (attrs != INVALID_FILE_ATTRIBUTES) {
        valid_photos.push_back(std::move(item));
      }
    }
    incoming.photos = std::move(valid_photos);
    for (auto& bday : incoming.birthdays) {
      bday.days_until = ComputeBirthdayDaysUntil(bday.month, bday.day, bday.year,
                                                 bday.is_recurring);
    }
    if (!incoming.birthdays.empty()) {
      std::stable_sort(
          incoming.birthdays.begin(), incoming.birthdays.end(),
          [](const DesktopWidgetBirthdayItem& a,
             const DesktopWidgetBirthdayItem& b) {
            return a.days_until < b.days_until;
          });
    }
    const int item_count = incoming.ItemCount();
    if (item_count == 0) {
      incoming.current_index = 0;
    } else {
      incoming.current_index =
          ((incoming.current_index % item_count) + item_count) % item_count;
    }

    std::unique_ptr<SlotWindow> reused;
    for (auto& existing : slots_) {
      if (existing && existing->data.slot_id == incoming.slot_id) {
        reused = std::move(existing);
        break;
      }
    }
    if (!reused) {
      reused = std::make_unique<SlotWindow>();
      reused->owner = this;
    }
    reused->data = std::move(incoming);
    updated.push_back(std::move(reused));
  }

  for (auto& leftover : slots_) {
    if (leftover) {
      DestroySlotWindow(leftover.get());
    }
  }
  slots_ = std::move(updated);

  if (!selected_slot_id.empty() && FindSlotConst(selected_slot_id) != nullptr) {
    selected_slot_id_ = selected_slot_id;
  } else if (FindSlotConst(selected_slot_id_) == nullptr && !slots_.empty()) {
    selected_slot_id_ = slots_.front()->data.slot_id;
  }

  for (size_t i = 0; i < slots_.size(); ++i) {
    SlotWindow* sw = slots_[i].get();
    if (sw->data.desktop_visible) {
      EnsureSlotWindowCreated(sw, static_cast<int>(i));
    }
    SyncSlotGeometry(sw);
    RebuildSlotSurface(sw);
    RefreshSlotVisibility(sw);
  }
  UpdateTrayTooltip();
}

void DesktopPhotoWidget::SetOptions(const std::string& slot_id,
                                    bool has_visible, bool visible,
                                    bool has_pin, bool always_on_top) {
  SlotWindow* slot =
      slot_id.empty() ? SelectedSlot() : FindSlot(slot_id);
  if (slot == nullptr) return;
  if (has_visible) slot->data.desktop_visible = visible;
  if (has_pin) slot->data.always_on_top = always_on_top;
  if (slot->data.desktop_visible && slot->widget_hwnd == nullptr) {
    int idx = 0;
    for (size_t i = 0; i < slots_.size(); ++i) {
      if (slots_[i].get() == slot) {
        idx = static_cast<int>(i);
        break;
      }
    }
    EnsureSlotWindowCreated(slot, idx);
    RebuildSlotSurface(slot);
  }
  RefreshSlotVisibility(slot);
}

bool DesktopPhotoWidget::is_frame_visible() const {
  const SlotWindow* s = SelectedSlotConst();
  return s != nullptr && s->data.desktop_visible;
}

bool DesktopPhotoWidget::is_always_on_top() const {
  const SlotWindow* s = SelectedSlotConst();
  return s == nullptr || s->data.always_on_top;
}

flutter::EncodableMap DesktopPhotoWidget::GetStatusSnapshot() const {
  flutter::EncodableMap slot_indexes;
  flutter::EncodableMap slot_visible;
  flutter::EncodableMap slot_pins;
  int visible_count = 0;
  for (const auto& sw : slots_) {
    slot_indexes[flutter::EncodableValue(sw->data.slot_id)] =
        flutter::EncodableValue(sw->data.current_index);
    slot_visible[flutter::EncodableValue(sw->data.slot_id)] =
        flutter::EncodableValue(sw->data.desktop_visible);
    slot_pins[flutter::EncodableValue(sw->data.slot_id)] =
        flutter::EncodableValue(sw->data.always_on_top);
    if (sw->data.desktop_visible) visible_count++;
  }
  const SlotWindow* sel = SelectedSlotConst();
  flutter::EncodableMap map;
  map[flutter::EncodableValue("installedCount")] =
      flutter::EncodableValue(visible_count);
  map[flutter::EncodableValue("canPin")] = flutter::EncodableValue(true);
  map[flutter::EncodableValue("currentIndex")] =
      flutter::EncodableValue(sel != nullptr ? sel->data.current_index : 0);
  map[flutter::EncodableValue("desktopSupported")] =
      flutter::EncodableValue(true);
  map[flutter::EncodableValue("desktopVisible")] =
      flutter::EncodableValue(sel != nullptr && sel->data.desktop_visible);
  map[flutter::EncodableValue("desktopAlwaysOnTop")] =
      flutter::EncodableValue(sel == nullptr || sel->data.always_on_top);
  map[flutter::EncodableValue("slotIndexes")] =
      flutter::EncodableValue(slot_indexes);
  map[flutter::EncodableValue("slotDesktopVisible")] =
      flutter::EncodableValue(slot_visible);
  map[flutter::EncodableValue("slotDesktopAlwaysOnTop")] =
      flutter::EncodableValue(slot_pins);
  return map;
}

DesktopPhotoWidget::SlotWindow* DesktopPhotoWidget::FindSlot(
    const std::string& slot_id) {
  for (auto& sw : slots_) {
    if (sw->data.slot_id == slot_id) return sw.get();
  }
  return slots_.empty() ? nullptr : slots_.front().get();
}

const DesktopPhotoWidget::SlotWindow* DesktopPhotoWidget::FindSlotConst(
    const std::string& slot_id) const {
  for (const auto& sw : slots_) {
    if (sw->data.slot_id == slot_id) return sw.get();
  }
  return nullptr;
}

DesktopPhotoWidget::SlotWindow* DesktopPhotoWidget::SelectedSlot() {
  SlotWindow* found = nullptr;
  for (auto& sw : slots_) {
    if (sw->data.slot_id == selected_slot_id_) {
      found = sw.get();
      break;
    }
  }
  return found != nullptr ? found : (slots_.empty() ? nullptr : slots_.front().get());
}

const DesktopPhotoWidget::SlotWindow* DesktopPhotoWidget::SelectedSlotConst()
    const {
  const SlotWindow* found = FindSlotConst(selected_slot_id_);
  return found != nullptr ? found : (slots_.empty() ? nullptr : slots_.front().get());
}

const DesktopWidgetPhoto* DesktopPhotoWidget::ActivePhoto(
    const SlotWindow* slot) const {
  if (slot == nullptr || slot->data.photos.empty()) return nullptr;
  const int safe_idx = (std::max)(
      0, (std::min)(slot->data.current_index,
                    static_cast<int>(slot->data.photos.size()) - 1));
  return &slot->data.photos[static_cast<size_t>(safe_idx)];
}

const DesktopWidgetBirthdayItem* DesktopPhotoWidget::ActiveBirthday(
    const SlotWindow* slot) const {
  if (slot == nullptr || slot->data.birthdays.empty()) return nullptr;
  const int safe_idx = (std::max)(
      0, (std::min)(slot->data.current_index,
                    static_cast<int>(slot->data.birthdays.size()) - 1));
  return &slot->data.birthdays[static_cast<size_t>(safe_idx)];
}

void DesktopPhotoWidget::DispatchSlotAction(const SlotWindow* slot,
                                            const std::string& action) const {
  if (!on_action_ || slot == nullptr) return;
  if (slot->data.IsBirthday()) {
    const DesktopWidgetBirthdayItem* active = ActiveBirthday(slot);
    if (active == nullptr) {
      const std::string resolved =
          (action == "open_gallery") ? "open_settings" : action;
      on_action_(resolved, slot->data.slot_id, slot->data.desktop_visible,
                 slot->data.always_on_top, nullptr);
      return;
    }
    DesktopWidgetPhoto synthetic;
    synthetic.id = active->id;
    synthetic.title = active->celebrant_name;
    synthetic.group_id = active->group_id;
    synthetic.group_name = active->group_name;
    const std::string resolved =
        (action == "open_gallery" && active->group_id.empty())
            ? "open_birthdays"
            : action;
    on_action_(resolved, slot->data.slot_id, slot->data.desktop_visible,
               slot->data.always_on_top, &synthetic);
    return;
  }

  const DesktopWidgetPhoto* active = ActivePhoto(slot);
  const std::string resolved =
      (action == "open_gallery" && active == nullptr) ? "open_settings"
                                                      : action;
  on_action_(resolved, slot->data.slot_id, slot->data.desktop_visible,
             slot->data.always_on_top, active);
}

void DesktopPhotoWidget::RebuildSlotSurface(SlotWindow* slot) {
  if (slot == nullptr) return;
  if (slot->cached_surface != nullptr) {
    DeleteObject(slot->cached_surface);
    slot->cached_surface = nullptr;
  }
  const int w = slot->data.FrameWidthPx();
  const int h = slot->data.FrameHeightPx();
  const COLORREF bg_col = ThemeBgColorRef(slot->data.theme_preset);
  if (slot->data.IsBirthday()) {
    const DesktopWidgetBirthdayItem* active = ActiveBirthday(slot);
    if (active != nullptr && !active->avatar_path.empty()) {
      slot->cached_surface =
          DecodeAspectFillBitmapWic(ToWide(active->avatar_path), 84, 84, false, bg_col);
    }
  } else {
    const DesktopWidgetPhoto* active = ActivePhoto(slot);
    if (active != nullptr) {
      slot->cached_surface = DecodeAspectFillBitmapWic(
          ToWide(active->path), w, h, slot->data.fit_mode == "contain", bg_col);
    }
  }
  if (slot->widget_hwnd != nullptr) {
    InvalidateRect(slot->widget_hwnd, nullptr, FALSE);
  }
}

void DesktopPhotoWidget::RefreshSlotVisibility(SlotWindow* slot) {
  if (slot == nullptr || slot->widget_hwnd == nullptr) return;
  if (slot->data.desktop_visible) {
    HWND insert_after =
        slot->data.always_on_top ? HWND_TOPMOST : HWND_NOTOPMOST;
    SetWindowPos(slot->widget_hwnd, insert_after, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    InvalidateRect(slot->widget_hwnd, nullptr, FALSE);
  } else {
    ShowWindow(slot->widget_hwnd, SW_HIDE);
  }
}

void DesktopPhotoWidget::ShowTrayContextMenu(
    const std::string& target_slot_id) {
  HWND menu_hwnd = tray_hwnd_ != nullptr ? tray_hwnd_ : host_window_;
  if (menu_hwnd == nullptr) return;
  SlotWindow* slot =
      target_slot_id.empty() ? SelectedSlot() : FindSlot(target_slot_id);
  menu_target_slot_id_ =
      slot != nullptr ? slot->data.slot_id : selected_slot_id_;

  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) return;

  if (slots_.size() > 1) {
    for (size_t i = 0; i < slots_.size(); ++i) {
      const auto& sw = slots_[i];
      std::wstring label =
          ToWide((sw->data.desktop_visible ? "Hide " : "Show ") + sw->data.name);
      AppendMenuW(menu, MF_STRING, kMenuSlotToggleBase + i, label.c_str());
    }
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  } else if (slot != nullptr) {
    AppendMenuW(menu, MF_STRING, kMenuToggleFrame,
                slot->data.desktop_visible ? L"Hide Desktop Widget"
                                           : L"Show Desktop Widget");
  }

  if (slot != nullptr && slot->data.ItemCount() > 0) {
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kMenuNext,
                slot->data.IsBirthday() ? L"Next Birthday" : L"Next Photo");
    AppendMenuW(menu, MF_STRING, kMenuPrev,
                slot->data.IsBirthday() ? L"Previous Birthday"
                                        : L"Previous Photo");
    if (!slot->data.IsBirthday()) {
      AppendMenuW(menu, MF_STRING, kMenuShuffle, L"Shuffle Photo");
    }
    AppendMenuW(menu, MF_STRING, kMenuOpenGallery,
                slot->data.IsBirthday() ? L"Open Celebration"
                                        : L"Open Gallery");
  }
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  if (slot != nullptr) {
    AppendMenuW(menu,
                MF_STRING |
                    (slot->data.always_on_top ? MF_CHECKED : MF_UNCHECKED),
                kMenuPinTop, L"Always on Top");
  }
  AppendMenuW(menu, MF_STRING, kMenuOpenApp, L"Open Worship Chat");

  POINT pt{};
  GetCursorPos(&pt);
  SetForegroundWindow(menu_hwnd);
  TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN, pt.x, pt.y, 0,
                 menu_hwnd, nullptr);
  DestroyMenu(menu);
}

int DesktopPhotoWidget::HitTestButton(const SlotWindow* slot, POINT pt) const {
  if (slot == nullptr) return kBtnNone;
  if (PtInRect(&slot->close_rect, pt)) return kBtnClose;
  if (PtInRect(&slot->pin_rect, pt)) return kBtnPin;
  if (slot->data.show_controls && slot->data.ItemCount() > 1) {
    if (PtInRect(&slot->prev_rect, pt)) return kBtnPrev;
    if (!slot->data.IsBirthday() && PtInRect(&slot->shuffle_rect, pt)) {
      return kBtnShuffle;
    }
    if (PtInRect(&slot->next_rect, pt)) return kBtnNext;
  }
  return kBtnNone;
}

void DesktopPhotoWidget::PaintSlotWindow(SlotWindow* slot, HDC hdc) {
  if (slot == nullptr) return;
  const int width = slot->data.FrameWidthPx();
  const int height = slot->data.FrameHeightPx();
  const COLORREF bg_color = ThemeBgColorRef(slot->data.theme_preset);
  const COLORREF accent_color =
      ParseAccentColorRef(slot->data.accent_color_hex, RGB(255, 45, 120));

  HDC mem_dc = CreateCompatibleDC(hdc);
  HBITMAP frame_bmp = CreateCompatibleBitmap(hdc, width, height);
  HGDIOBJ old_bmp = SelectObject(mem_dc, frame_bmp);

  RECT full_rect{0, 0, width, height};
  HBRUSH bg = CreateSolidBrush(bg_color);
  FillRect(mem_dc, &full_rect, bg);
  DeleteObject(bg);

  if (slot->data.IsBirthday()) {
    const DesktopWidgetBirthdayItem* bday = ActiveBirthday(slot);
    if (bday == nullptr) {
      const std::wstring wname = ToWide(slot->data.name);
      RECT title_rect{16, height / 2 - 22, width - 16, height / 2};
      RECT hint_rect{16, height / 2 + 2, width - 16, height / 2 + 22};
      DrawGlyphText(mem_dc, title_rect,
                    wname.empty() ? L"Birthdays" : wname.c_str(),
                    RGB(255, 255, 255), 14, true);
      DrawGlyphText(mem_dc, hint_rect, L"Click to sync birthdays",
                    RGB(190, 186, 210), 11, false);
    } else {
      const int days = ComputeBirthdayDaysUntil(bday->month, bday->day,
                                                bday->year, bday->is_recurring);
      std::string badge_str = "IN " + std::to_string(days) + " DAYS";
      COLORREF badge_col = accent_color;
      if (days == 0) {
        badge_str = "TODAY BIRTHDAY";
        badge_col = RGB(255, 77, 141);
      } else if (days == 1) {
        badge_str = "TOMORROW";
      }
      RECT badge_rect{12, 12, width - 72, 32};
      HFONT badge_font = CreateFontW(
          -11, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
          OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
      HGDIOBJ old_bfont = SelectObject(mem_dc, badge_font);
      SetBkMode(mem_dc, TRANSPARENT);
      SetTextColor(mem_dc, badge_col);
      DrawTextW(mem_dc, ToWide(badge_str).c_str(), -1, &badge_rect,
                DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
      SelectObject(mem_dc, old_bfont);
      DeleteObject(badge_font);

      const int avatar_x = (width - 84) / 2;
      const int avatar_y = 42;
      if (slot->cached_surface != nullptr) {
        HDC src_dc = CreateCompatibleDC(hdc);
        HGDIOBJ old_src = SelectObject(src_dc, slot->cached_surface);
        BitBlt(mem_dc, avatar_x, avatar_y, 84, 84, src_dc, 0, 0, SRCCOPY);
        SelectObject(src_dc, old_src);
        DeleteDC(src_dc);
      }
      RECT avatar_border{avatar_x - 1, avatar_y - 1, avatar_x + 85,
                         avatar_y + 85};
      HBRUSH accent_brush = CreateSolidBrush(accent_color);
      FrameRect(mem_dc, &avatar_border, accent_brush);
      DeleteObject(accent_brush);

      RECT bname_rect{14, 134, width - 14, 174};
      DrawGlyphText(mem_dc, bname_rect, ToWide(bday->celebrant_name).c_str(),
                    RGB(255, 255, 255), 14, true);

      const std::string date_text =
          days == 0 ? (FormatMonthDay(bday->month, bday->day) + " \u2022 Today")
                    : FormatMonthDay(bday->month, bday->day);
      RECT bdate_rect{14, 174, width - 14, 194};
      DrawGlyphText(mem_dc, bdate_rect, ToWide(date_text).c_str(),
                    RGB(255, 107, 157), 12, true);

      if (slot->data.show_upcoming_list) {
        for (int off = 1; off <= 2; ++off) {
          if (slot->data.birthdays.size() <= static_cast<size_t>(off)) break;
          const auto& up = slot->data.birthdays[
              (slot->data.current_index + off) % slot->data.birthdays.size()];
          const int udays = ComputeBirthdayDaysUntil(up.month, up.day, up.year,
                                                     up.is_recurring);
          const std::string cd =
              udays == 0 ? "Today"
                         : (udays == 1 ? "Tomorrow"
                                       : (std::to_string(udays) + "d"));
          const std::string line = "\u2022 " + up.celebrant_name + " - " +
                                   FormatMonthDay(up.month, up.day) + " (" +
                                   cd + ")";
          const int top_y = 204 + (off - 1) * 18;
          RECT up_rect{14, top_y, width - 14, top_y + 18};
          HFONT up_font = CreateFontW(
              -10, 0, 0, 0, FW_MEDIUM, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
              OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
              DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
          HGDIOBJ old_ufont = SelectObject(mem_dc, up_font);
          SetBkMode(mem_dc, TRANSPARENT);
          SetTextColor(mem_dc, RGB(212, 208, 230));
          DrawTextW(mem_dc, ToWide(line).c_str(), -1, &up_rect,
                    DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS |
                        DT_NOPREFIX);
          SelectObject(mem_dc, old_ufont);
          DeleteObject(up_font);
        }
      }

      if (slot->data.show_counter && slot->data.birthdays.size() > 1) {
        const std::string counter =
            std::to_string(slot->data.current_index + 1) + " / " +
            std::to_string(slot->data.birthdays.size());
        RECT cnt_rect{12, height - 34, slot->prev_rect.left - 8, height - 14};
        HFONT cnt_font = CreateFontW(
            -11, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
            OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
            DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
        HGDIOBJ old_cfont = SelectObject(mem_dc, cnt_font);
        SetBkMode(mem_dc, TRANSPARENT);
        SetTextColor(mem_dc, accent_color);
        DrawTextW(mem_dc, ToWide(counter).c_str(), -1, &cnt_rect,
                  DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_NOPREFIX);
        SelectObject(mem_dc, old_cfont);
        DeleteObject(cnt_font);
      }
      if (slot->data.show_controls && slot->data.birthdays.size() > 1) {
        DrawCircleButton(mem_dc, slot->prev_rect, accent_color);
        DrawGlyphText(mem_dc, slot->prev_rect, L"\x2039", RGB(255, 255, 255),
                      16, true);
        DrawCircleButton(mem_dc, slot->next_rect, accent_color);
        DrawGlyphText(mem_dc, slot->next_rect, L"\x203A", RGB(255, 255, 255),
                      16, true);
      }
    }

    DrawCircleButton(
        mem_dc, slot->pin_rect,
        slot->data.always_on_top ? accent_color : RGB(150, 150, 175));
    DrawGlyphText(
        mem_dc, slot->pin_rect,
        slot->data.always_on_top ? L"\x2605" : L"\x25CB",
        slot->data.always_on_top ? accent_color : RGB(210, 210, 225), 11,
        true);
    DrawCircleButton(mem_dc, slot->close_rect, RGB(255, 110, 140));
    DrawGlyphText(mem_dc, slot->close_rect, L"\x2715", RGB(255, 255, 255), 11,
                  true);

    if (slot->data.border_width > 0.05) {
      HBRUSH border_brush = CreateSolidBrush(accent_color);
      FrameRect(mem_dc, &full_rect, border_brush);
      DeleteObject(border_brush);
    }

    BitBlt(hdc, 0, 0, width, height, mem_dc, 0, 0, SRCCOPY);
    SelectObject(mem_dc, old_bmp);
    DeleteObject(frame_bmp);
    DeleteDC(mem_dc);
    return;
  }

  if (slot->cached_surface != nullptr) {
    HDC src_dc = CreateCompatibleDC(hdc);
    HGDIOBJ old_src = SelectObject(src_dc, slot->cached_surface);
    BitBlt(mem_dc, 0, 0, width, height, src_dc, 0, 0, SRCCOPY);
    SelectObject(src_dc, old_src);
    DeleteDC(src_dc);
  } else {
    const std::wstring wname = ToWide(slot->data.name);
    RECT title_rect{16, height / 2 - 22, width - 16, height / 2};
    RECT hint_rect{16, height / 2 + 2, width - 16, height / 2 + 22};
    DrawGlyphText(mem_dc, title_rect,
                  wname.empty() ? L"Worship Chat" : wname.c_str(),
                  RGB(255, 255, 255), 14, true);
    DrawGlyphText(mem_dc, hint_rect, L"Click to pin photo or video",
                  RGB(190, 186, 210), 11, false);
  }

  const DesktopWidgetPhoto* active = ActivePhoto(slot);
  if (active != nullptr && active->media_type == "video" &&
      slot->data.show_video_badge) {
    HBRUSH pill_bg = CreateSolidBrush(RGB(15, 14, 24));
    HPEN pill_pen = CreatePen(PS_SOLID, 1, accent_color);
    HGDIOBJ old_pb = SelectObject(mem_dc, pill_bg);
    HGDIOBJ old_pp = SelectObject(mem_dc, pill_pen);
    RoundRect(mem_dc, 10, 10, 74, 30, 8, 8);
    SelectObject(mem_dc, old_pb);
    SelectObject(mem_dc, old_pp);
    DeleteObject(pill_bg);
    DeleteObject(pill_pen);
    RECT vrect{10, 10, 74, 30};
    DrawGlyphText(mem_dc, vrect, L"\x25B6 VIDEO", accent_color, 10, true);
  }

  // Top-right Pin and Close controls.
  DrawCircleButton(
      mem_dc, slot->pin_rect,
      slot->data.always_on_top ? accent_color : RGB(150, 150, 175));
  DrawGlyphText(
      mem_dc, slot->pin_rect, slot->data.always_on_top ? L"\x2605" : L"\x25CB",
      slot->data.always_on_top ? accent_color : RGB(210, 210, 225), 11,
      true);
  DrawCircleButton(mem_dc, slot->close_rect, RGB(255, 110, 140));
  DrawGlyphText(mem_dc, slot->close_rect, L"\x2715", RGB(255, 255, 255), 11,
                true);

  const bool has_multiple = slot->data.photos.size() > 1;
  if (active != nullptr && (slot->data.show_title || slot->data.show_counter)) {
    const int text_right =
        (slot->data.show_controls && has_multiple) ? slot->prev_rect.left - 8
                                                   : width - 12;

    if (slot->data.show_title) {
      const std::string title =
          active->title.empty() ? slot->data.source_label : active->title;
      const std::wstring wtitle = ToWide(title);
      HFONT title_font = CreateFontW(
          -13, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
          OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
      HGDIOBJ old_font = SelectObject(mem_dc, title_font);
      SetBkMode(mem_dc, TRANSPARENT);
      SetTextColor(mem_dc, RGB(255, 255, 255));
      RECT title_rect{12, height - 46, text_right, height - 26};
      DrawTextW(mem_dc, wtitle.c_str(), -1, &title_rect,
                DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS |
                    DT_NOPREFIX);
      SelectObject(mem_dc, old_font);
      DeleteObject(title_font);
    }

    std::string sub = slot->data.show_title ? active->subtitle : "";
    if (slot->data.show_counter && has_multiple) {
      const std::string counter =
          std::to_string(slot->data.current_index + 1) + " / " +
          std::to_string(slot->data.photos.size());
      sub = sub.empty() ? counter : (sub + " \u2022 " + counter);
    }
    if (!sub.empty()) {
      const std::wstring wsub = ToWide(sub);
      HFONT sub_font = CreateFontW(
          -11, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
          OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
      HGDIOBJ old_sfont = SelectObject(mem_dc, sub_font);
      SetTextColor(mem_dc, accent_color);
      RECT sub_rect{12, height - 27, text_right, height - 10};
      DrawTextW(mem_dc, wsub.c_str(), -1, &sub_rect,
                DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS |
                    DT_NOPREFIX);
      SelectObject(mem_dc, old_sfont);
      DeleteObject(sub_font);
    }
  }

  if (active != nullptr && slot->data.show_controls && has_multiple) {
    DrawCircleButton(mem_dc, slot->prev_rect, accent_color);
    DrawGlyphText(mem_dc, slot->prev_rect, L"\x2039", RGB(255, 255, 255), 16,
                  true);

    DrawCircleButton(mem_dc, slot->shuffle_rect, accent_color);
    DrawGlyphText(mem_dc, slot->shuffle_rect, L"\x21C4", accent_color, 12,
                  true);

    DrawCircleButton(mem_dc, slot->next_rect, accent_color);
    DrawGlyphText(mem_dc, slot->next_rect, L"\x203A", RGB(255, 255, 255), 16,
                  true);
  }

  if (slot->data.border_width > 0.05) {
    HBRUSH border_brush = CreateSolidBrush(accent_color);
    FrameRect(mem_dc, &full_rect, border_brush);
    DeleteObject(border_brush);
  }

  BitBlt(hdc, 0, 0, width, height, mem_dc, 0, 0, SRCCOPY);
  SelectObject(mem_dc, old_bmp);
  DeleteObject(frame_bmp);
  DeleteDC(mem_dc);
}

void DesktopPhotoWidget::SaveSlotPosition(const SlotWindow* slot) {
  if (slot == nullptr || slot->widget_hwnd == nullptr) return;
  RECT rc{};
  if (!GetWindowRect(slot->widget_hwnd, &rc)) return;
  HKEY hKey = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kRegSubKey, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &hKey, nullptr) ==
      ERROR_SUCCESS) {
    const DWORD x = static_cast<DWORD>(rc.left);
    const DWORD y = static_cast<DWORD>(rc.top);
    const std::wstring x_name =
        slot->data.slot_id == "default"
            ? L"OriginX"
            : ToWide("OriginX_" + slot->data.slot_id);
    const std::wstring y_name =
        slot->data.slot_id == "default"
            ? L"OriginY"
            : ToWide("OriginY_" + slot->data.slot_id);
    RegSetValueExW(hKey, x_name.c_str(), 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&x), sizeof(DWORD));
    RegSetValueExW(hKey, y_name.c_str(), 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&y), sizeof(DWORD));
    RegCloseKey(hKey);
  }
}

bool DesktopPhotoWidget::LoadSavedSlotPosition(const std::string& slot_id,
                                               int* out_x, int* out_y) const {
  HKEY hKey = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kRegSubKey, 0, KEY_QUERY_VALUE,
                    &hKey) != ERROR_SUCCESS) {
    return false;
  }
  const std::wstring x_name =
      slot_id == "default" ? L"OriginX" : ToWide("OriginX_" + slot_id);
  const std::wstring y_name =
      slot_id == "default" ? L"OriginY" : ToWide("OriginY_" + slot_id);
  DWORD x = 0;
  DWORD y = 0;
  DWORD size = sizeof(DWORD);
  const bool has_x =
      RegQueryValueExW(hKey, x_name.c_str(), nullptr, nullptr,
                       reinterpret_cast<BYTE*>(&x), &size) == ERROR_SUCCESS;
  size = sizeof(DWORD);
  const bool has_y =
      RegQueryValueExW(hKey, y_name.c_str(), nullptr, nullptr,
                       reinterpret_cast<BYTE*>(&y), &size) == ERROR_SUCCESS;
  RegCloseKey(hKey);
  if (!has_x || !has_y) return false;
  *out_x = static_cast<int>(x);
  *out_y = static_cast<int>(y);
  return true;
}

LRESULT CALLBACK DesktopPhotoWidget::TrayWndProc(HWND hwnd, UINT message,
                                                 WPARAM wparam,
                                                 LPARAM lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<DesktopPhotoWidget*>(cs->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    return DefWindowProcW(hwnd, message, wparam, lparam);
  }
  auto* self =
      reinterpret_cast<DesktopPhotoWidget*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (self != nullptr) {
    return self->HandleTrayMessage(hwnd, message, wparam, lparam);
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT DesktopPhotoWidget::HandleTrayMessage(HWND hwnd, UINT message,
                                              WPARAM wparam,
                                              LPARAM lparam) noexcept {
  switch (message) {
    case kTrayCallbackMsg: {
      if (lparam == WM_LBUTTONUP) {
        SlotWindow* slot = SelectedSlot();
        if (slot != nullptr) {
          const bool next_vis = !slot->data.desktop_visible;
          SetOptions(slot->data.slot_id, true, next_vis, false, true);
          if (on_action_) {
            on_action_(next_vis ? "show" : "closed", slot->data.slot_id,
                       slot->data.desktop_visible, slot->data.always_on_top,
                       ActivePhoto(slot));
          }
        }
      } else if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
      }
      return 0;
    }
    case WM_COMMAND: {
      const UINT cmd = LOWORD(wparam);
      if (cmd >= kMenuSlotToggleBase &&
          cmd < kMenuSlotToggleBase + slots_.size()) {
        auto* sw = slots_[cmd - kMenuSlotToggleBase].get();
        const bool next_vis = !sw->data.desktop_visible;
        SetOptions(sw->data.slot_id, true, next_vis, false, true);
        if (on_action_) {
          on_action_(next_vis ? "show" : "closed", sw->data.slot_id,
                     sw->data.desktop_visible, sw->data.always_on_top,
                     ActivePhoto(sw));
        }
        return 0;
      }
      SlotWindow* slot = FindSlot(menu_target_slot_id_);
      const std::string sid =
          slot != nullptr ? slot->data.slot_id : selected_slot_id_;
      const bool vis = slot != nullptr && slot->data.desktop_visible;
      const bool top = slot == nullptr || slot->data.always_on_top;
      const DesktopWidgetPhoto* photo =
          slot != nullptr ? ActivePhoto(slot) : nullptr;
      switch (cmd) {
        case kMenuToggleFrame:
          if (slot != nullptr) {
            const bool next_vis = !slot->data.desktop_visible;
            SetOptions(sid, true, next_vis, false, true);
            if (on_action_) {
              on_action_(next_vis ? "show" : "closed", sid, next_vis, top,
                         photo);
            }
          }
          break;
        case kMenuNext:
          DispatchSlotAction(slot, "next");
          break;
        case kMenuPrev:
          DispatchSlotAction(slot, "prev");
          break;
        case kMenuShuffle:
          DispatchSlotAction(slot, "shuffle");
          break;
        case kMenuPinTop:
          if (slot != nullptr) {
            const bool next_pin = !slot->data.always_on_top;
            SetOptions(sid, false, false, true, next_pin);
            DispatchSlotAction(slot, "toggle_pin");
          }
          break;
        case kMenuOpenGallery:
          if (host_window_ != nullptr) {
            ShowWindow(host_window_, SW_RESTORE);
            SetForegroundWindow(host_window_);
          }
          DispatchSlotAction(slot, "open_gallery");
          break;
        case kMenuOpenApp:
          if (host_window_ != nullptr) {
            ShowWindow(host_window_, SW_RESTORE);
            SetForegroundWindow(host_window_);
          }
          break;
      }
      return 0;
    }
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT CALLBACK DesktopPhotoWidget::SlotWndProc(HWND hwnd, UINT message,
                                                 WPARAM wparam,
                                                 LPARAM lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* slot = static_cast<SlotWindow*>(cs->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(slot));
    return DefWindowProcW(hwnd, message, wparam, lparam);
  }
  auto* slot = reinterpret_cast<SlotWindow*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (slot != nullptr && slot->owner != nullptr) {
    return slot->owner->HandleSlotMessage(slot, hwnd, message, wparam, lparam);
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT DesktopPhotoWidget::HandleSlotMessage(SlotWindow* slot, HWND hwnd,
                                              UINT message, WPARAM wparam,
                                              LPARAM lparam) noexcept {
  switch (message) {
    case WM_PAINT: {
      PAINTSTRUCT ps{};
      HDC hdc = BeginPaint(hwnd, &ps);
      PaintSlotWindow(slot, hdc);
      EndPaint(hwnd, &ps);
      return 0;
    }
    case WM_ERASEBKGND:
      return 1;
    case WM_LBUTTONDOWN: {
      POINT pt{static_cast<int>(static_cast<short>(LOWORD(lparam))),
               static_cast<int>(static_cast<short>(HIWORD(lparam)))};
      slot->down_button_id = HitTestButton(slot, pt);
      slot->is_dragging = (slot->down_button_id == kBtnNone);
      slot->has_dragged = false;
      GetCursorPos(&slot->drag_start_cursor);
      RECT rc{};
      GetWindowRect(hwnd, &rc);
      slot->drag_start_origin = POINT{rc.left, rc.top};
      SetCapture(hwnd);
      return 0;
    }
    case WM_MOUSEMOVE: {
      if (slot->is_dragging) {
        POINT cur{};
        GetCursorPos(&cur);
        const int dx = cur.x - slot->drag_start_cursor.x;
        const int dy = cur.y - slot->drag_start_cursor.y;
        if (dx * dx + dy * dy > 16) {
          slot->has_dragged = true;
        }
        if (slot->has_dragged) {
          SetWindowPos(hwnd, nullptr, slot->drag_start_origin.x + dx,
                       slot->drag_start_origin.y + dy, 0, 0,
                       SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      return 0;
    }
    case WM_LBUTTONUP: {
      ReleaseCapture();
      POINT pt{static_cast<int>(static_cast<short>(LOWORD(lparam))),
               static_cast<int>(static_cast<short>(HIWORD(lparam)))};
      const int up_btn = HitTestButton(slot, pt);
      const bool clicked_same_btn =
          (slot->down_button_id != kBtnNone && slot->down_button_id == up_btn);
      const bool was_drag = slot->has_dragged;
      slot->is_dragging = false;
      slot->has_dragged = false;

      if (clicked_same_btn) {
        std::string action;
        switch (up_btn) {
          case kBtnPrev:
            action = "prev";
            break;
          case kBtnShuffle:
            action = "shuffle";
            break;
          case kBtnNext:
            action = "next";
            break;
          case kBtnPin:
            slot->data.always_on_top = !slot->data.always_on_top;
            RefreshSlotVisibility(slot);
            action = "toggle_pin";
            break;
          case kBtnClose:
            slot->data.desktop_visible = false;
            RefreshSlotVisibility(slot);
            action = "closed";
            break;
        }
        if (!action.empty()) {
          DispatchSlotAction(slot, action);
        }
      } else if (was_drag) {
        SaveSlotPosition(slot);
      } else {
        const std::string& tap = slot->data.tap_action;
        if (tap == "none") {
          // Intentionally no action on body tap.
        } else if (tap == "next_item") {
          DispatchSlotAction(slot, "next");
        } else if (tap == "open_settings" || tap == "open_birthdays") {
          if (host_window_ != nullptr) {
            ShowWindow(host_window_, SW_RESTORE);
            SetForegroundWindow(host_window_);
          }
          DispatchSlotAction(slot, tap);
        } else {
          if (host_window_ != nullptr) {
            ShowWindow(host_window_, SW_RESTORE);
            SetForegroundWindow(host_window_);
          }
          DispatchSlotAction(slot, "open_gallery");
        }
      }
      slot->down_button_id = kBtnNone;
      return 0;
    }
    case WM_RBUTTONUP: {
      ShowTrayContextMenu(slot->data.slot_id);
      return 0;
    }
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

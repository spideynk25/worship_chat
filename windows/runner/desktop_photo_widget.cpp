#include "desktop_photo_widget.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <wincodec.h>

#include <algorithm>
#include <cstdint>
#include <cstring>

#include "resource.h"

namespace {

constexpr UINT kTrayCallbackMsg = WM_APP + 201;
constexpr UINT kTrayIconId = 1;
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

HBITMAP DecodeAspectFillBitmapWic(const std::wstring& path, int target_w,
                                    int target_h) {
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
  const double scale = (std::max)(scale_x, scale_y);
  const double scaled_w = static_cast<double>(src_w) * scale;
  const double scaled_h = static_cast<double>(src_h) * scale;
  const double offset_x = (scaled_w - static_cast<double>(target_w)) * 0.5;
  const double offset_y = (scaled_h - static_cast<double>(target_h)) * 0.5;

  const int scrim_top = target_h - 92;

  for (int y = 0; y < target_h; ++y) {
    int sy = static_cast<int>((static_cast<double>(y) + offset_y) / scale);
    sy = (std::max)(0, (std::min)(static_cast<int>(src_h) - 1, sy));

    // Dark obsidian gradient fade at bottom of card for legibility.
    double scrim_alpha = 0.0;
    if (y >= scrim_top) {
      const double t =
          static_cast<double>(y - scrim_top) / static_cast<double>(target_h - scrim_top);
      scrim_alpha = (std::min)(0.88, t * 0.88);
    }
    const double inv_alpha = 1.0 - scrim_alpha;

    for (int x = 0; x < target_w; ++x) {
      int sx = static_cast<int>((static_cast<double>(x) + offset_x) / scale);
      sx = (std::max)(0, (std::min)(static_cast<int>(src_w) - 1, sx));
      const size_t src_idx =
          (static_cast<size_t>(sy) * src_w + static_cast<size_t>(sx)) * 4;
      const size_t dst_idx =
          (static_cast<size_t>(y) * static_cast<size_t>(target_w) +
           static_cast<size_t>(x)) *
          4;

      const uint8_t b = static_cast<uint8_t>(
          src_pixels[src_idx + 0] * inv_alpha + 23.0 * scrim_alpha);
      const uint8_t g = static_cast<uint8_t>(
          src_pixels[src_idx + 1] * inv_alpha + 14.0 * scrim_alpha);
      const uint8_t r = static_cast<uint8_t>(
          src_pixels[src_idx + 2] * inv_alpha + 15.0 * scrim_alpha);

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

}  // namespace

DesktopPhotoWidget::~DesktopPhotoWidget() { Destroy(); }

void DesktopPhotoWidget::Initialize(HWND host_window,
                                    ActionCallback on_action) {
  host_window_ = host_window;
  on_action_ = std::move(on_action);
  EnsureWindowCreated();
  RegisterTrayIcon();
}

void DesktopPhotoWidget::Destroy() {
  UnregisterTrayIcon();
  if (cached_surface_ != nullptr) {
    DeleteObject(cached_surface_);
    cached_surface_ = nullptr;
  }
  if (widget_hwnd_ != nullptr) {
    DestroyWindow(widget_hwnd_);
    widget_hwnd_ = nullptr;
  }
}

void DesktopPhotoWidget::EnsureWindowCreated() {
  if (widget_hwnd_ != nullptr) return;

  static bool class_registered = false;
  HINSTANCE instance = GetModuleHandleW(nullptr);
  if (!class_registered) {
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = WndProc;
    wc.hInstance = instance;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kWidgetClassName;
    RegisterClassExW(&wc);
    class_registered = true;
  }

  int pos_x = 120;
  int pos_y = 80;
  if (!LoadSavedPosition(&pos_x, &pos_y)) {
    RECT work_area{};
    if (SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0)) {
      pos_x = static_cast<int>(work_area.right) - width_ - 28;
      pos_y = static_cast<int>(work_area.top) + 32;
    }
  }

  widget_hwnd_ = CreateWindowExW(
      WS_EX_TOOLWINDOW, kWidgetClassName, L"Worship Chat Widget",
      WS_POPUP | WS_CLIPCHILDREN, pos_x, pos_y, width_, height_, nullptr,
      nullptr, instance, this);

  if (widget_hwnd_ != nullptr) {
    const DWORD corner_pref = 2;  // DWMWCP_ROUND on Windows 11
    DwmSetWindowAttribute(widget_hwnd_, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &corner_pref, sizeof(corner_pref));

    prev_rect_ = RECT{width_ - 94, height_ - 38, width_ - 68, height_ - 12};
    shuffle_rect_ = RECT{width_ - 64, height_ - 38, width_ - 38, height_ - 12};
    next_rect_ = RECT{width_ - 34, height_ - 38, width_ - 8, height_ - 12};
    pin_rect_ = RECT{width_ - 64, 10, width_ - 38, 36};
    close_rect_ = RECT{width_ - 34, 10, width_ - 8, 36};
  }
}

void DesktopPhotoWidget::RegisterTrayIcon() {
  if (tray_added_ || widget_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = widget_hwnd_;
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
  if (!tray_added_ || widget_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = widget_hwnd_;
  nid.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_added_ = false;
}

void DesktopPhotoWidget::UpdateTrayTooltip() {
  if (!tray_added_ || widget_hwnd_ == nullptr) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = widget_hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_TIP;
  const DesktopWidgetPhoto* active = ActivePhoto();
  std::wstring tip = L"Worship Chat Widget";
  if (active != nullptr) {
    const std::string label =
        active->title.empty() ? source_label_ : active->title;
    const std::wstring wlabel = ToWide(label);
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
  photos_.clear();
  for (auto& item : photos) {
    if (item.path.empty()) continue;
    const DWORD attrs = GetFileAttributesW(ToWide(item.path).c_str());
    if (attrs != INVALID_FILE_ATTRIBUTES) {
      photos_.push_back(std::move(item));
    }
  }
  if (photos_.empty()) {
    current_index_ = 0;
  } else {
    const int count = static_cast<int>(photos_.size());
    current_index_ = ((current_index % count) + count) % count;
  }
  show_title_ = show_title;
  source_label_ = source_label.empty() ? "Worship Chat" : source_label;
  desktop_visible_ = desktop_visible;
  always_on_top_ = always_on_top;

  RebuildCachedSurface();
  UpdateTrayTooltip();
  RefreshWindowVisibility();
}

void DesktopPhotoWidget::SetOptions(bool has_visible, bool visible,
                                    bool has_pin, bool always_on_top) {
  if (has_visible) desktop_visible_ = visible;
  if (has_pin) always_on_top_ = always_on_top;
  RefreshWindowVisibility();
}

flutter::EncodableMap DesktopPhotoWidget::GetStatusSnapshot() const {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("installedCount")] =
      flutter::EncodableValue(desktop_visible_ ? 1 : 0);
  map[flutter::EncodableValue("canPin")] = flutter::EncodableValue(true);
  map[flutter::EncodableValue("currentIndex")] =
      flutter::EncodableValue(current_index_);
  map[flutter::EncodableValue("desktopSupported")] =
      flutter::EncodableValue(true);
  map[flutter::EncodableValue("desktopVisible")] =
      flutter::EncodableValue(desktop_visible_);
  map[flutter::EncodableValue("desktopAlwaysOnTop")] =
      flutter::EncodableValue(always_on_top_);
  return map;
}

const DesktopWidgetPhoto* DesktopPhotoWidget::ActivePhoto() const {
  if (photos_.empty()) return nullptr;
  const int safe_idx =
      (std::max)(0, (std::min)(current_index_, static_cast<int>(photos_.size()) - 1));
  return &photos_[static_cast<size_t>(safe_idx)];
}

void DesktopPhotoWidget::RebuildCachedSurface() {
  if (cached_surface_ != nullptr) {
    DeleteObject(cached_surface_);
    cached_surface_ = nullptr;
  }
  const DesktopWidgetPhoto* active = ActivePhoto();
  if (active != nullptr) {
    cached_surface_ =
        DecodeAspectFillBitmapWic(ToWide(active->path), width_, height_);
  }
  if (widget_hwnd_ != nullptr) {
    InvalidateRect(widget_hwnd_, nullptr, FALSE);
  }
}

void DesktopPhotoWidget::RefreshWindowVisibility() {
  if (widget_hwnd_ == nullptr) return;
  if (desktop_visible_) {
    HWND insert_after = always_on_top_ ? HWND_TOPMOST : HWND_NOTOPMOST;
    SetWindowPos(widget_hwnd_, insert_after, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    InvalidateRect(widget_hwnd_, nullptr, FALSE);
  } else {
    ShowWindow(widget_hwnd_, SW_HIDE);
  }
}

void DesktopPhotoWidget::ShowTrayContextMenu() {
  if (widget_hwnd_ == nullptr) return;
  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) return;

  AppendMenuW(menu, MF_STRING, kMenuToggleFrame,
              desktop_visible_ ? L"Hide Desktop Widget"
                               : L"Show Desktop Widget");
  if (!photos_.empty()) {
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kMenuNext, L"Next Photo");
    AppendMenuW(menu, MF_STRING, kMenuPrev, L"Previous Photo");
    AppendMenuW(menu, MF_STRING, kMenuShuffle, L"Shuffle Photo");
    AppendMenuW(menu, MF_STRING, kMenuOpenGallery, L"Open Gallery for Photo");
  }
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu,
              MF_STRING | (always_on_top_ ? MF_CHECKED : MF_UNCHECKED),
              kMenuPinTop, L"Always on Top");
  AppendMenuW(menu, MF_STRING, kMenuOpenApp, L"Open Worship Chat");

  POINT pt{};
  GetCursorPos(&pt);
  SetForegroundWindow(widget_hwnd_);
  TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN, pt.x, pt.y, 0,
                 widget_hwnd_, nullptr);
  DestroyMenu(menu);
}

int DesktopPhotoWidget::HitTestButton(POINT pt) const {
  if (PtInRect(&close_rect_, pt)) return kBtnClose;
  if (PtInRect(&pin_rect_, pt)) return kBtnPin;
  if (photos_.size() > 1) {
    if (PtInRect(&prev_rect_, pt)) return kBtnPrev;
    if (PtInRect(&shuffle_rect_, pt)) return kBtnShuffle;
    if (PtInRect(&next_rect_, pt)) return kBtnNext;
  }
  return kBtnNone;
}

void DesktopPhotoWidget::PaintWindow(HDC hdc) {
  HDC mem_dc = CreateCompatibleDC(hdc);
  HBITMAP frame_bmp = CreateCompatibleBitmap(hdc, width_, height_);
  HGDIOBJ old_bmp = SelectObject(mem_dc, frame_bmp);

  RECT full_rect{0, 0, width_, height_};
  HBRUSH bg = CreateSolidBrush(RGB(22, 20, 38));
  FillRect(mem_dc, &full_rect, bg);
  DeleteObject(bg);

  if (cached_surface_ != nullptr) {
    HDC src_dc = CreateCompatibleDC(hdc);
    HGDIOBJ old_src = SelectObject(src_dc, cached_surface_);
    BitBlt(mem_dc, 0, 0, width_, height_, src_dc, 0, 0, SRCCOPY);
    SelectObject(src_dc, old_src);
    DeleteDC(src_dc);
  } else {
    RECT msg_rect{16, height_ / 2 - 28, width_ - 16, height_ / 2 + 28};
    DrawGlyphText(mem_dc, msg_rect, L"No Photos Pinned", RGB(255, 255, 255),
                  14, true);
  }

  // Top-right Pin and Close controls.
  DrawCircleButton(mem_dc, pin_rect_,
                   always_on_top_ ? RGB(255, 215, 0) : RGB(150, 150, 175));
  DrawGlyphText(mem_dc, pin_rect_, always_on_top_ ? L"\x2605" : L"\x25CB",
                always_on_top_ ? RGB(255, 215, 0) : RGB(210, 210, 225), 11,
                true);
  DrawCircleButton(mem_dc, close_rect_, RGB(255, 110, 140));
  DrawGlyphText(mem_dc, close_rect_, L"\x2715", RGB(255, 255, 255), 11, true);

  const DesktopWidgetPhoto* active = ActivePhoto();
  const bool has_multiple = photos_.size() > 1;
  if (active != nullptr && show_title_) {
    const std::string title =
        active->title.empty() ? source_label_ : active->title;
    const std::wstring wtitle = ToWide(title);
    const int text_right = has_multiple ? prev_rect_.left - 8 : width_ - 12;

    HFONT title_font = CreateFontW(
        -13, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
        OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
        DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
    HGDIOBJ old_font = SelectObject(mem_dc, title_font);
    SetBkMode(mem_dc, TRANSPARENT);
    SetTextColor(mem_dc, RGB(255, 255, 255));
    RECT title_rect{12, height_ - 46, text_right, height_ - 26};
    DrawTextW(mem_dc, wtitle.c_str(), -1, &title_rect,
              DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS |
                  DT_NOPREFIX);
    SelectObject(mem_dc, old_font);
    DeleteObject(title_font);

    std::string sub = active->subtitle;
    if (has_multiple) {
      const std::string counter = std::to_string(current_index_ + 1) + " / " +
                                  std::to_string(photos_.size());
      sub = sub.empty() ? counter : (sub + " \u2022 " + counter);
    }
    if (!sub.empty()) {
      const std::wstring wsub = ToWide(sub);
      HFONT sub_font = CreateFontW(
          -11, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
          OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
      HGDIOBJ old_sfont = SelectObject(mem_dc, sub_font);
      SetTextColor(mem_dc, RGB(255, 215, 0));
      RECT sub_rect{12, height_ - 27, text_right, height_ - 10};
      DrawTextW(mem_dc, wsub.c_str(), -1, &sub_rect,
                DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS |
                    DT_NOPREFIX);
      SelectObject(mem_dc, old_sfont);
      DeleteObject(sub_font);
    }
  }

  if (active != nullptr && has_multiple) {
    DrawCircleButton(mem_dc, prev_rect_, RGB(255, 215, 0));
    DrawGlyphText(mem_dc, prev_rect_, L"\x2039", RGB(255, 255, 255), 16, true);

    DrawCircleButton(mem_dc, shuffle_rect_, RGB(255, 215, 0));
    DrawGlyphText(mem_dc, shuffle_rect_, L"\x21C4", RGB(255, 215, 0), 12,
                  true);

    DrawCircleButton(mem_dc, next_rect_, RGB(255, 215, 0));
    DrawGlyphText(mem_dc, next_rect_, L"\x203A", RGB(255, 255, 255), 16, true);
  }

  HBRUSH border_brush = CreateSolidBrush(RGB(255, 45, 120));
  FrameRect(mem_dc, &full_rect, border_brush);
  DeleteObject(border_brush);

  BitBlt(hdc, 0, 0, width_, height_, mem_dc, 0, 0, SRCCOPY);
  SelectObject(mem_dc, old_bmp);
  DeleteObject(frame_bmp);
  DeleteDC(mem_dc);
}

void DesktopPhotoWidget::SaveWindowPosition() {
  if (widget_hwnd_ == nullptr) return;
  RECT rc{};
  if (!GetWindowRect(widget_hwnd_, &rc)) return;
  HKEY hKey = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kRegSubKey, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &hKey, nullptr) ==
      ERROR_SUCCESS) {
    const DWORD x = static_cast<DWORD>(rc.left);
    const DWORD y = static_cast<DWORD>(rc.top);
    RegSetValueExW(hKey, L"OriginX", 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&x), sizeof(DWORD));
    RegSetValueExW(hKey, L"OriginY", 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&y), sizeof(DWORD));
    RegCloseKey(hKey);
  }
}

bool DesktopPhotoWidget::LoadSavedPosition(int* out_x, int* out_y) const {
  HKEY hKey = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kRegSubKey, 0, KEY_QUERY_VALUE,
                    &hKey) != ERROR_SUCCESS) {
    return false;
  }
  DWORD x = 0;
  DWORD y = 0;
  DWORD size = sizeof(DWORD);
  const bool has_x = RegQueryValueExW(hKey, L"OriginX", nullptr, nullptr,
                                      reinterpret_cast<BYTE*>(&x), &size) ==
                     ERROR_SUCCESS;
  size = sizeof(DWORD);
  const bool has_y = RegQueryValueExW(hKey, L"OriginY", nullptr, nullptr,
                                      reinterpret_cast<BYTE*>(&y), &size) ==
                     ERROR_SUCCESS;
  RegCloseKey(hKey);
  if (!has_x || !has_y) return false;
  *out_x = static_cast<int>(x);
  *out_y = static_cast<int>(y);
  return true;
}

LRESULT CALLBACK DesktopPhotoWidget::WndProc(HWND hwnd, UINT message,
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
    return self->HandleMessage(hwnd, message, wparam, lparam);
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT DesktopPhotoWidget::HandleMessage(HWND hwnd, UINT message,
                                          WPARAM wparam,
                                          LPARAM lparam) noexcept {
  switch (message) {
    case WM_PAINT: {
      PAINTSTRUCT ps{};
      HDC hdc = BeginPaint(hwnd, &ps);
      PaintWindow(hdc);
      EndPaint(hwnd, &ps);
      return 0;
    }
    case WM_ERASEBKGND:
      return 1;
    case WM_LBUTTONDOWN: {
      POINT pt{static_cast<int>(static_cast<short>(LOWORD(lparam))),
               static_cast<int>(static_cast<short>(HIWORD(lparam)))};
      down_button_id_ = HitTestButton(pt);
      is_dragging_ = (down_button_id_ == kBtnNone);
      has_dragged_ = false;
      GetCursorPos(&drag_start_cursor_);
      RECT rc{};
      GetWindowRect(hwnd, &rc);
      drag_start_origin_ = POINT{rc.left, rc.top};
      SetCapture(hwnd);
      return 0;
    }
    case WM_MOUSEMOVE: {
      if (is_dragging_) {
        POINT cur{};
        GetCursorPos(&cur);
        const int dx = cur.x - drag_start_cursor_.x;
        const int dy = cur.y - drag_start_cursor_.y;
        if (dx * dx + dy * dy > 16) {
          has_dragged_ = true;
        }
        if (has_dragged_) {
          SetWindowPos(hwnd, nullptr, drag_start_origin_.x + dx,
                       drag_start_origin_.y + dy, 0, 0,
                       SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      return 0;
    }
    case WM_LBUTTONUP: {
      ReleaseCapture();
      POINT pt{static_cast<int>(static_cast<short>(LOWORD(lparam))),
               static_cast<int>(static_cast<short>(HIWORD(lparam)))};
      const int up_btn = HitTestButton(pt);
      const bool clicked_same_btn =
          (down_button_id_ != kBtnNone && down_button_id_ == up_btn);
      const bool was_drag = has_dragged_;
      is_dragging_ = false;
      has_dragged_ = false;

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
            always_on_top_ = !always_on_top_;
            RefreshWindowVisibility();
            action = "toggle_pin";
            break;
          case kBtnClose:
            desktop_visible_ = false;
            RefreshWindowVisibility();
            action = "closed";
            break;
        }
        if (!action.empty() && on_action_) {
          on_action_(action, ActivePhoto());
        }
      } else if (was_drag) {
        SaveWindowPosition();
      } else if (!photos_.empty()) {
        if (host_window_ != nullptr) {
          ShowWindow(host_window_, SW_RESTORE);
          SetForegroundWindow(host_window_);
        }
        if (on_action_) {
          on_action_("open_gallery", ActivePhoto());
        }
      }
      down_button_id_ = kBtnNone;
      return 0;
    }
    case WM_RBUTTONUP: {
      ShowTrayContextMenu();
      return 0;
    }
    case kTrayCallbackMsg: {
      if (lparam == WM_LBUTTONUP) {
        desktop_visible_ = !desktop_visible_;
        RefreshWindowVisibility();
        if (on_action_) {
          on_action_(desktop_visible_ ? "show" : "closed", ActivePhoto());
        }
      } else if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
      }
      return 0;
    }
    case WM_COMMAND: {
      const UINT cmd = LOWORD(wparam);
      switch (cmd) {
        case kMenuToggleFrame:
          desktop_visible_ = !desktop_visible_;
          RefreshWindowVisibility();
          if (on_action_) {
            on_action_(desktop_visible_ ? "show" : "closed", ActivePhoto());
          }
          break;
        case kMenuNext:
          if (on_action_) on_action_("next", ActivePhoto());
          break;
        case kMenuPrev:
          if (on_action_) on_action_("prev", ActivePhoto());
          break;
        case kMenuShuffle:
          if (on_action_) on_action_("shuffle", ActivePhoto());
          break;
        case kMenuPinTop:
          always_on_top_ = !always_on_top_;
          RefreshWindowVisibility();
          if (on_action_) on_action_("toggle_pin", ActivePhoto());
          break;
        case kMenuOpenGallery:
          if (host_window_ != nullptr) {
            ShowWindow(host_window_, SW_RESTORE);
            SetForegroundWindow(host_window_);
          }
          if (on_action_) on_action_("open_gallery", ActivePhoto());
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

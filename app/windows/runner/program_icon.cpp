#include "program_icon.h"

#include <windows.h>

#include <shlobj.h>

namespace {

constexpr int kSize = 64;

std::wstring Wide(const std::string& utf8) {
  const int length =
      MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (length <= 1) return std::wstring();
  std::wstring out(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), length);
  out.resize(length - 1);
  return out;
}

// The pixels of |bitmap| as 32 bits each, rows from the top.
bool Read(HDC screen, HBITMAP bitmap, int width, int height,
          std::vector<uint8_t>* out) {
  BITMAPINFO info = {};
  info.bmiHeader.biSize = sizeof(info.bmiHeader);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  out->assign(static_cast<size_t>(width) * height * 4, 0);
  return GetDIBits(screen, bitmap, 0, height, out->data(), &info,
                   DIB_RGB_COLORS) == height;
}

}  // namespace

ProgramIcon ReadProgramIcon(const std::string& path) {
  ProgramIcon out;
  HICON icon = nullptr;
  if (SHDefExtractIconW(Wide(path).c_str(), 0, 0, &icon, nullptr, kSize) !=
          S_OK ||
      !icon) {
    return out;
  }
  ICONINFO parts = {};
  if (GetIconInfo(icon, &parts)) {
    BITMAP shape = {};
    if (parts.hbmColor &&
        GetObjectW(parts.hbmColor, sizeof(shape), &shape) != 0) {
      HDC screen = GetDC(nullptr);
      std::vector<uint8_t> colour, mask;
      if (Read(screen, parts.hbmColor, shape.bmWidth, shape.bmHeight,
               &colour)) {
        bool any_alpha = false;
        for (size_t i = 3; i < colour.size(); i += 4) {
          if (colour[i] != 0) {
            any_alpha = true;
            break;
          }
        }
        // (an old icon with no alpha: what the mask leaves is solid)
        if (!any_alpha &&
            Read(screen, parts.hbmMask, shape.bmWidth, shape.bmHeight,
                 &mask)) {
          for (size_t i = 0; i < colour.size(); i += 4) {
            colour[i + 3] = mask[i] == 0 ? 255 : 0;
          }
        }
        for (size_t i = 0; i < colour.size(); i += 4) {
          const int alpha = colour[i + 3];
          for (int c = 0; c < 3; c++) {
            colour[i + c] = static_cast<uint8_t>(colour[i + c] * alpha / 255);
          }
        }
        out.width = shape.bmWidth;
        out.height = shape.bmHeight;
        out.pixels = std::move(colour);
      }
      ReleaseDC(nullptr, screen);
    }
    if (parts.hbmColor) DeleteObject(parts.hbmColor);
    if (parts.hbmMask) DeleteObject(parts.hbmMask);
  }
  DestroyIcon(icon);
  return out;
}

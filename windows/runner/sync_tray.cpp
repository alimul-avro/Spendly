#include "sync_tray.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include "app_title.h"
#include "resource.h"

namespace {

constexpr UINT kTrayId = 1;
constexpr UINT kTrayMessage = WM_APP + 0x4e;
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";

UINT ShowMessage() {
  static const UINT message =
      ::RegisterWindowMessageW((std::wstring(kAppTitle) + L".Show").c_str());
  return message;
}

// Explorer sends it after it started again, when all icons are gone.
UINT TaskbarMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarCreated");
  return message;
}

std::wstring OwnPath() {
  std::wstring path(32768, L'\0');
  path.resize(::GetModuleFileNameW(nullptr, path.data(),
                                   static_cast<DWORD>(path.size())));
  return path;
}

bool SetStartWithWindows(bool on) {
  if (!on) {
    const LSTATUS status =
        ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kAppTitle);
    return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
  }
  const std::wstring command = L"\"" + OwnPath() + L"\" --hidden";
  return ::RegSetKeyValueW(
             HKEY_CURRENT_USER, kRunKey, kAppTitle, REG_SZ, command.c_str(),
             static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

bool StartsWithWindows() {
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kAppTitle, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

std::wstring Wide(const std::string& text) {
  if (text.empty()) return L"";
  const int length = ::MultiByteToWideChar(
      CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring out(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        out.data(), length);
  return out;
}

}  // namespace

SyncTray::SyncTray(HWND window, flutter::FlutterEngine* engine)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      engine->messenger(), "local_sync/background",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleCall(call, std::move(result));
  });
}

SyncTray::~SyncTray() {
  quitting_ = true;
  SetText(L"");
  channel_->SetMethodCallHandler(nullptr);
}

bool SyncTray::ShowRunning() {
  const std::wstring own = OwnPath();
  HWND window = nullptr;
  while ((window = ::FindWindowExW(nullptr, window,
                                   L"FLUTTER_RUNNER_WIN32_WINDOW",
                                   kAppTitle)) != nullptr) {
    DWORD id = 0;
    ::GetWindowThreadProcessId(window, &id);
    const HANDLE process =
        ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, id);
    if (process == nullptr) continue;
    std::wstring path(32768, L'\0');
    DWORD size = static_cast<DWORD>(path.size());
    const bool known =
        ::QueryFullProcessImageNameW(process, 0, path.data(), &size) != 0;
    ::CloseHandle(process);
    path.resize(known ? size : 0);
    if (::_wcsicmp(path.c_str(), own.c_str()) != 0) continue;
    ::AllowSetForegroundWindow(id);
    ::PostMessageW(window, ShowMessage(), 0, 0);
    return true;
  }
  return false;
}

void SyncTray::Update(DWORD action) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kTrayId;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_SHARED));
  ::wcsncpy_s(data.szTip, (std::wstring(kAppTitle) + L": " + text_).c_str(),
              _TRUNCATE);
  ::Shell_NotifyIconW(action, &data);
}

void SyncTray::SetText(const std::wstring& text) {
  if (text == text_) return;
  const bool had = !text_.empty();
  text_ = text;
  if (!text.empty()) {
    Update(had ? NIM_MODIFY : NIM_ADD);
    return;
  }
  Update(NIM_DELETE);
  // Without the icon nobody could reach a hidden window.
  if (!quitting_ && !::IsWindowVisible(window_) && ::IsWindow(window_)) {
    ::ShowWindow(window_, SW_SHOWMINNOACTIVE);
  }
}

void SyncTray::ShowWindowAgain() {
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window_);
}

void SyncTray::Menu() {
  const HMENU menu = ::CreatePopupMenu();
  ::AppendMenuW(menu, MF_STRING, 1,
                (std::wstring(L"Open ") + kAppTitle).c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, 2, L"Quit");
  ::SetMenuDefaultItem(menu, 1, FALSE);
  POINT at;
  ::GetCursorPos(&at);
  ::SetForegroundWindow(window_);  // So that a click elsewhere closes it.
  const int chosen = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                      at.x, at.y, 0, window_, nullptr);
  ::DestroyMenu(menu);
  if (chosen == 1) {
    ShowWindowAgain();
  } else if (chosen == 2) {
    quitting_ = true;
    ::PostMessageW(window_, WM_CLOSE, 0, 0);
  }
}

bool SyncTray::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == ShowMessage()) {
    ShowWindowAgain();
    return true;
  }
  if (message == TaskbarMessage() && !text_.empty()) {
    Update(NIM_ADD);
  } else if (message == WM_CLOSE && !text_.empty() && !quitting_) {
    ::ShowWindow(window_, SW_HIDE);
    channel_->InvokeMethod("hidden", std::make_unique<Value>());
    return true;
  } else if (message == kTrayMessage) {
    if (LOWORD(lparam) == WM_LBUTTONUP) ShowWindowAgain();
    if (LOWORD(lparam) == WM_RBUTTONUP) Menu();
    return true;
  }
  return false;
}

void SyncTray::HandleCall(const flutter::MethodCall<Value>& call,
                          std::unique_ptr<flutter::MethodResult<Value>> result) {
  const auto& name = call.method_name();
  if (name == "keep") {
    const auto* text = std::get_if<std::string>(call.arguments());
    SetText(text == nullptr ? L"" : Wide(*text));
    result->Success(Value(true));
  } else if (name == "isHidden") {
    result->Success(Value(::IsWindowVisible(window_) == FALSE));
  } else if (name == "setStartWithWindows") {
    const auto* on = std::get_if<bool>(call.arguments());
    result->Success(Value(SetStartWithWindows(on != nullptr && *on)));
  } else if (name == "startsWithWindows") {
    result->Success(Value(StartsWithWindows()));
  } else {
    result->NotImplemented();
  }
}

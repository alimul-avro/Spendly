#ifndef RUNNER_SYNC_TRAY_H_
#define RUNNER_SYNC_TRAY_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

// Keeps the app running in the tray while local sync stays connected. Without
// that, closing the window ends the app as usual.
class SyncTray {
 public:
  SyncTray(HWND window, flutter::FlutterEngine* engine);
  ~SyncTray();

  SyncTray(const SyncTray&) = delete;
  SyncTray& operator=(const SyncTray&) = delete;

  // Called for every message of the window. Returns true when nothing else
  // may handle it.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

  // After a start without a window. The icon is the only way to it then.
  void StartHidden() { SetText(L"Local sync"); }

  // Shows the window of this app when it already runs from the same file.
  static bool ShowRunning();

 private:
  using Value = flutter::EncodableValue;

  void HandleCall(const flutter::MethodCall<Value>& call,
                  std::unique_ptr<flutter::MethodResult<Value>> result);
  // Keeps an icon in the tray that says [text], or removes it when empty.
  void SetText(const std::wstring& text);
  void Update(DWORD action);
  void Menu();
  void ShowWindowAgain();

  HWND window_;
  bool quitting_ = false;
  std::wstring text_;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;
};

#endif  // RUNNER_SYNC_TRAY_H_

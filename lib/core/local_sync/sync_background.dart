import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps the app running without a window for local sync: in the tray on Windows, and with a
/// quiet notification on Android. See KeepConnected.kt and sync_tray.cpp.
class SyncBackground {
  SyncBackground._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'network') onNetwork?.call();
      if (call.method == 'hidden') onHidden?.call();
    });
  }

  static final SyncBackground instance = SyncBackground._();
  static const _channel = MethodChannel('local_sync/background');

  /// The phone joined a Wi-Fi network.
  void Function()? onNetwork;

  /// The window went to the tray.
  void Function()? onHidden;

  bool _told = false;
  String? _kept;

  Future<bool> _call(String method, [Object? arguments]) async {
    if (!Platform.isAndroid && !Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Keeps running and shows [text], or stops doing so when it is null.
  Future<void> keep(String? text) async {
    // The first time also without a text, because the system may have started the app for this.
    if (_told && text == _kept) return;
    _told = true;
    _kept = text;
    await _call('keep', text);
  }

  /// Whether Android lets the app work while the phone sleeps.
  Future<bool> unrestricted() async => !Platform.isAndroid || await _call('unrestricted');
  Future<void> allowBackground() => _call('allowBackground');

  /// Whether the app runs only in the tray now.
  Future<bool> isHidden() async => Platform.isWindows && await _call('isHidden');
  Future<bool> startsWithWindows() async => Platform.isWindows && await _call('startsWithWindows');
  Future<void> setStartWithWindows(bool on) => _call('setStartWithWindows', on);
}

/// Completes when the app gets a window, after Android started it without one.
Future<void> firstWindow() {
  final observer = _WindowObserver();
  WidgetsBinding.instance.addObserver(observer);
  return observer.shown.future.whenComplete(() => WidgetsBinding.instance.removeObserver(observer));
}

class _WindowObserver with WidgetsBindingObserver {
  final shown = Completer<void>();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.detached && !shown.isCompleted) shown.complete();
  }
}

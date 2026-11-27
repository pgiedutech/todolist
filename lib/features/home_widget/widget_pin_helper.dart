import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_sync_service.dart';

enum WidgetPinStatus {
  /// Pinning prompt was shown or accepted by the launcher.
  requested,

  /// Launcher does not support programmatic pinning (show manual instructions).
  unsupportedLauncher,

  /// Widget is already installed on the home screen.
  alreadyPinned,
}

/// Wraps Android 8+ `HomeWidget.requestPinWidget()` along with installed-widget
/// detection and dismissal persistence.
class HomeWidgetPinHelper {
  const HomeWidgetPinHelper._();

  static const String _dismissedPrefKey = 'eleven11_widget_prompt_dismissed';

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dismissedPrefKey) ?? false;
  }

  static Future<void> markDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissedPrefKey, true);
  }

  static Future<bool> isPinSupported() async {
    if (!_isAndroid) return false;
    try {
      return await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isWidgetAlreadyPinned() async {
    if (!_isAndroid) return false;
    try {
      final installed = await HomeWidget.getInstalledWidgets();
      return installed.any(
        (w) =>
            w.androidClassName?.contains(WidgetSyncService.androidWidgetName) ==
            true,
      );
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Returns whether the in-app "Add to home screen" card should be displayed.
  static Future<({bool shouldShow, bool pinSupported})> checkPromptState() async {
    if (!_isAndroid) {
      return (shouldShow: false, pinSupported: false);
    }
    if (await isDismissed()) {
      return (shouldShow: false, pinSupported: false);
    }
    if (await isWidgetAlreadyPinned()) {
      return (shouldShow: false, pinSupported: false);
    }
    final supported = await isPinSupported();
    return (shouldShow: true, pinSupported: supported);
  }

  /// Attempts to pin the Eleven11 Progress widget directly via the launcher.
  static Future<WidgetPinStatus> requestPin() async {
    if (!_isAndroid) return WidgetPinStatus.unsupportedLauncher;
    if (await isWidgetAlreadyPinned()) return WidgetPinStatus.alreadyPinned;

    final supported = await isPinSupported();
    if (!supported) return WidgetPinStatus.unsupportedLauncher;

    try {
      await HomeWidget.requestPinWidget(
        androidName: WidgetSyncService.androidWidgetName,
        qualifiedAndroidName: WidgetSyncService.qualifiedAndroidWidgetName,
      );
      return WidgetPinStatus.requested;
    } on MissingPluginException {
      return WidgetPinStatus.unsupportedLauncher;
    } catch (_) {
      return WidgetPinStatus.unsupportedLauncher;
    }
  }
}

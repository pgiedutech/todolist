import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../achievements/achievements_screen.dart';
import '../badges/badge_engine.dart';
import '../badges/badge_service.dart';
import '../notifications/services/notification_navigation.dart';
import '../streaks/streak_screen.dart';
import '../streaks/streak_service.dart';
import 'widget_progress_data.dart';

/// Bridges Eleven11's existing gamification data layer (StreakService,
/// BadgeService, and Supabase achievements) with the native Android
/// `Eleven11WidgetProvider` via `home_widget`.
class WidgetSyncService {
  WidgetSyncService._();

  static final WidgetSyncService instance = WidgetSyncService._();

  static const String androidWidgetName = 'Eleven11WidgetProvider';
  static const String qualifiedAndroidWidgetName =
      'com.eleven11.eleven11.Eleven11WidgetProvider';

  bool _initialized = false;
  bool _syncInFlight = false;
  Timer? _debounceTimer;
  StreamSubscription<Uri?>? _widgetClickSub;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Sets up badge-change listeners and widget tap deep-link routing.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    BadgeService.changes.addListener(scheduleSync);

    if (!_isAndroid) return;

    try {
      _widgetClickSub = HomeWidget.widgetClicked.listen(handleWidgetUri);
      final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (initialUri != null) {
        // Wait for the navigator and AuthGate to mount before pushing.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          handleWidgetUri(initialUri);
        });
      }
    } on MissingPluginException {
      // Safe fallback in unit/widget tests without platform channels.
    } catch (e) {
      debugPrint('WidgetSyncService initialize error: $e');
    }
  }

  /// Debounces rapid activity bursts (e.g., completing multiple tasks) into a
  /// single battery-friendly widget refresh.
  void scheduleSync({Duration delay = const Duration(milliseconds: 600)}) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      unawaited(syncNow());
    });
  }

  /// Reads the latest streaks, 7-day activity, achievements, and badges from
  /// the existing data layer, writes display-only values to HomeWidget storage,
  /// and requests an Android AppWidget redraw.
  Future<void> syncNow() async {
    if (!_isAndroid || _syncInFlight) return;

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      await clearOnLogout();
      return;
    }

    _syncInFlight = true;
    try {
      final streakService = StreakService();
      final badgeService = BadgeService(client: client);

      StreakData? streakData;
      List<Map<String, dynamic>> weeklyActivity = const [];
      List<BadgeResult> badgeResults = const [];
      List<Map<String, dynamic>> allAchievements = const [];
      List<Map<String, dynamic>> unlockedAchievements = const [];

      await Future.wait<void>([
        streakService
            .getStreaks()
            .then<void>((v) => streakData = v)
            .catchError((Object e) {
              debugPrint('Widget sync streak error: $e');
            }),
        streakService
            .getWeeklyActivity()
            .then<void>((v) => weeklyActivity = v)
            .catchError((Object e) {
              debugPrint('Widget sync weekly activity error: $e');
            }),
        badgeService
            .load()
            .then<void>((v) => badgeResults = v)
            .catchError((Object e) {
              debugPrint('Widget sync badge error: $e');
            }),
        client
            .from('achievements')
            .select('id, name')
            .eq('is_active', true)
            .then<void>(
              (v) => allAchievements = List<Map<String, dynamic>>.from(v),
            )
            .catchError((Object e) {
              debugPrint('Widget sync achievements error: $e');
            }),
        client
            .from('user_achievements')
            .select('achievement_id, earned_at')
            .eq('user_id', user.id)
            .order('earned_at', ascending: false)
            .then<void>(
              (v) => unlockedAchievements = List<Map<String, dynamic>>.from(v),
            )
            .catchError((Object e) {
              debugPrint('Widget sync user_achievements error: $e');
            }),
      ]);

      final now = DateTime.now();
      final activeAchievementIds = {
        for (final a in allAchievements)
          if (a['id'] != null) a['id'].toString(),
      };
      final unlockedIds = {
        for (final u in unlockedAchievements)
          if (u['achievement_id'] != null &&
              activeAchievementIds.contains(u['achievement_id'].toString()))
            u['achievement_id'].toString(),
      };

      final earnedBadgesCount = badgeResults.where((r) => r.earned).length;
      final recentBadgeIds = WidgetProgressData.selectRecentBadgeIds(
        badgeResults,
        limit: 4,
      );

      final payload = WidgetProgressData(
        isLoggedIn: true,
        currentStreak: streakData?.overall ?? 0,
        longestStreak: streakData?.overallLongest ?? 0,
        last7DaysCompleted: WidgetProgressData.buildLast7Days(
          weeklyActivity,
          today: now,
        ),
        syncDate: WidgetProgressData.formatLocalDate(now),
        achievementsUnlocked: unlockedIds.length,
        achievementsTotal: allAchievements.length,
        latestAchievementTitle: WidgetProgressData.extractLatestAchievementTitle(
          allAchievements,
          unlockedAchievements,
        ),
        badgesCount: earnedBadgesCount,
        recentBadgeIds: recentBadgeIds,
        lastUpdatedLabel: WidgetProgressData.formatLastUpdated(now),
      );

      await _writePayloadAndRefresh(payload);
    } catch (e) {
      debugPrint('WidgetSyncService syncNow error: $e');
    } finally {
      _syncInFlight = false;
    }
  }

  /// Clears display data on logout so the widget shows the signed-out state.
  Future<void> clearOnLogout() async {
    if (!_isAndroid) return;
    _debounceTimer?.cancel();
    await _writePayloadAndRefresh(WidgetProgressData.signedOut());
  }

  Future<void> _writePayloadAndRefresh(WidgetProgressData data) async {
    try {
      final map = data.toWidgetStorageMap();
      for (final entry in map.entries) {
        await HomeWidget.saveWidgetData(entry.key, entry.value);
      }
      await HomeWidget.updateWidget(
        androidName: androidWidgetName,
        qualifiedAndroidName: qualifiedAndroidWidgetName,
      );
    } on MissingPluginException {
      // Ignore in test environments without native plugin bindings.
    } catch (e) {
      debugPrint('WidgetSyncService write/update error: $e');
    }
  }

  /// Routes `com.eleven11.eleven11://` widget deep links to the matching screen.
  void handleWidgetUri(Uri? uri) {
    if (uri == null || uri.scheme != 'com.eleven11.eleven11') return;

    // Never interfere with Supabase auth or Google Calendar OAuth callbacks.
    if (uri.host == 'login-callback' ||
        uri.host == 'google-calendar-callback') {
      return;
    }

    // Only navigate into feature screens if the user is signed in.
    if (Supabase.instance.client.auth.currentUser == null) return;

    final nav = NotificationNavigation.navigatorKey.currentState;
    if (nav == null) return;

    switch (uri.host) {
      case 'streaks':
        nav.push(MaterialPageRoute(builder: (_) => const StreakScreen()));
        break;
      case 'achievements':
      case 'badges':
        nav.push(MaterialPageRoute(builder: (_) => const AchievementsScreen()));
        break;
      case 'home':
      default:
        break;
    }
  }

  void dispose() {
    _debounceTimer?.cancel();
    _widgetClickSub?.cancel();
    BadgeService.changes.removeListener(scheduleSync);
    _initialized = false;
  }
}

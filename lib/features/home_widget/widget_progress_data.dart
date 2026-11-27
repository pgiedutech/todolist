import 'package:intl/intl.dart';

import '../badges/badge_engine.dart';

/// Shared storage keys written by [WidgetSyncService] and read by
/// `Eleven11WidgetProvider.kt`. Contains display values only (no tokens or PII).
class WidgetStorageKeys {
  const WidgetStorageKeys._();

  static const String isLoggedIn = 'widget_is_logged_in';
  static const String currentStreak = 'widget_current_streak';
  static const String longestStreak = 'widget_longest_streak';
  static const String last7Days = 'widget_last_7_days';
  static const String syncDate = 'widget_sync_date';
  static const String achievementsUnlocked = 'widget_achievements_unlocked';
  static const String achievementsTotal = 'widget_achievements_total';
  static const String latestAchievement = 'widget_latest_achievement';
  static const String badgesCount = 'widget_badges_count';
  static const String recentBadges = 'widget_recent_badges';
  static const String lastUpdated = 'widget_last_updated';
}

/// Immutable, display-only snapshot serialized to Android HomeWidget storage.
class WidgetProgressData {
  const WidgetProgressData({
    required this.isLoggedIn,
    required this.currentStreak,
    required this.longestStreak,
    required this.last7DaysCompleted,
    required this.syncDate,
    required this.achievementsUnlocked,
    required this.achievementsTotal,
    required this.latestAchievementTitle,
    required this.badgesCount,
    required this.recentBadgeIds,
    required this.lastUpdatedLabel,
  });

  final bool isLoggedIn;
  final int currentStreak;
  final int longestStreak;

  /// Exactly 7 booleans ordered oldest (today - 6 days) to newest (today).
  final List<bool> last7DaysCompleted;

  /// Local calendar date (`yyyy-MM-dd`) when this snapshot was synced.
  final String syncDate;

  final int achievementsUnlocked;
  final int achievementsTotal;
  final String latestAchievementTitle;
  final int badgesCount;

  /// Up to 4 most recently earned [BadgeId.name] values, newest first.
  final List<String> recentBadgeIds;

  /// Short human-readable timestamp shown as offline fallback (e.g. "4:05 PM").
  final String lastUpdatedLabel;

  factory WidgetProgressData.signedOut({DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    return WidgetProgressData(
      isLoggedIn: false,
      currentStreak: 0,
      longestStreak: 0,
      last7DaysCompleted: const [false, false, false, false, false, false, false],
      syncDate: formatLocalDate(timestamp),
      achievementsUnlocked: 0,
      achievementsTotal: 0,
      latestAchievementTitle: '',
      badgesCount: 0,
      recentBadgeIds: const [],
      lastUpdatedLabel: '',
    );
  }

  /// True when the widget should show the "Start your first streak" empty state.
  bool get isEmptyState =>
      !isLoggedIn ||
      (currentStreak == 0 &&
          longestStreak == 0 &&
          achievementsUnlocked == 0 &&
          badgesCount == 0 &&
          !last7DaysCompleted.any((done) => done));

  /// Encodes [last7DaysCompleted] as a 7-character `'1'`/`'0'` bitstring.
  String get last7DaysMask {
    final normalized = List<bool>.generate(
      7,
      (i) => i < last7DaysCompleted.length ? last7DaysCompleted[i] : false,
    );
    return normalized.map((done) => done ? '1' : '0').join();
  }

  /// Serializes to the flat key/value map stored in Android `HomeWidgetPreferences`.
  Map<String, Object> toWidgetStorageMap() {
    return {
      WidgetStorageKeys.isLoggedIn: isLoggedIn,
      WidgetStorageKeys.currentStreak: currentStreak < 0 ? 0 : currentStreak,
      WidgetStorageKeys.longestStreak: longestStreak < 0 ? 0 : longestStreak,
      WidgetStorageKeys.last7Days: last7DaysMask,
      WidgetStorageKeys.syncDate: syncDate,
      WidgetStorageKeys.achievementsUnlocked:
          achievementsUnlocked < 0 ? 0 : achievementsUnlocked,
      WidgetStorageKeys.achievementsTotal:
          achievementsTotal < 0 ? 0 : achievementsTotal,
      WidgetStorageKeys.latestAchievement: latestAchievementTitle.trim(),
      WidgetStorageKeys.badgesCount: badgesCount < 0 ? 0 : badgesCount,
      WidgetStorageKeys.recentBadges: recentBadgeIds.take(4).join(','),
      WidgetStorageKeys.lastUpdated: lastUpdatedLabel.trim(),
    };
  }

  /// Formats a [DateTime] as `yyyy-MM-dd` using its local calendar fields.
  static String formatLocalDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  /// Formats a short "last updated" label (e.g. `4:05 PM`).
  static String formatLastUpdated(DateTime dateTime) {
    return DateFormat.jm().format(dateTime);
  }

  /// Maps rows from Supabase `user_daily_activity` to 7 booleans ordered
  /// from `today - 6 days` (index 0) to `today` (index 6).
  static List<bool> buildLast7Days(
    List<Map<String, dynamic>> weeklyRecords, {
    DateTime? today,
  }) {
    final anchor = today ?? DateTime.now();
    final baseDay = DateTime(anchor.year, anchor.month, anchor.day);

    final activeDates = <String>{};
    for (final record in weeklyRecords) {
      final rawDate = record['activity_date']?.toString();
      if (rawDate == null || rawDate.isEmpty) continue;
      final dateKey = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
      final motivationDone = record['motivation_done'] == true;
      final taskDone = record['task_done'] == true;
      if (motivationDone || taskDone) {
        activeDates.add(dateKey);
      }
    }

    return List<bool>.generate(7, (index) {
      final day = baseDay.subtract(Duration(days: 6 - index));
      return activeDates.contains(formatLocalDate(day));
    });
  }

  /// Returns up to [limit] most recently earned badge IDs sorted newest-first.
  static List<String> selectRecentBadgeIds(
    List<BadgeResult> results, {
    int limit = 4,
  }) {
    final earned = results.where((r) => r.earned).toList()
      ..sort((a, b) {
        final aDate = a.earnedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = b.earnedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });
    return earned.take(limit).map((r) => r.definition.id.name).toList();
  }

  /// Extracts the title of the most recently unlocked achievement from
  /// Supabase `achievements` and `user_achievements` rows.
  static String extractLatestAchievementTitle(
    List<Map<String, dynamic>> allAchievements,
    List<Map<String, dynamic>> userAchievements,
  ) {
    if (allAchievements.isEmpty || userAchievements.isEmpty) return '';

    final nameById = <String, String>{
      for (final item in allAchievements)
        if (item['id'] != null)
          item['id'].toString(): (item['name']?.toString() ?? '').trim(),
    };

    final sortedUnlocked = [...userAchievements]
      ..sort((a, b) {
        final aTime = DateTime.tryParse(a['earned_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = DateTime.tryParse(b['earned_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

    for (final unlocked in sortedUnlocked) {
      final id = unlocked['achievement_id']?.toString();
      if (id == null) continue;
      final name = nameById[id];
      if (name != null && name.isNotEmpty) return name;
    }
    return '';
  }
}

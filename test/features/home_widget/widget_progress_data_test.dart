import 'package:eleven11/features/badges/badge_engine.dart';
import 'package:eleven11/features/home_widget/widget_progress_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WidgetProgressData serialization', () {
    test('serializes active user progress to flat display-only keys', () {
      const data = WidgetProgressData(
        isLoggedIn: true,
        currentStreak: 12,
        longestStreak: 21,
        last7DaysCompleted: [true, true, false, true, true, true, true],
        syncDate: '2026-11-27',
        achievementsUnlocked: 4,
        achievementsTotal: 12,
        latestAchievementTitle: 'Week Warrior',
        badgesCount: 5,
        recentBadgeIds: [
          'planner',
          'earlyBird',
          'taskMaster',
          'firstGoal',
          'noteTaker',
        ],
        lastUpdatedLabel: '4:05 PM',
      );

      final map = data.toWidgetStorageMap();

      expect(data.isEmptyState, isFalse);
      expect(map[WidgetStorageKeys.isLoggedIn], isTrue);
      expect(map[WidgetStorageKeys.currentStreak], 12);
      expect(map[WidgetStorageKeys.longestStreak], 21);
      expect(map[WidgetStorageKeys.last7Days], '1101111');
      expect(map[WidgetStorageKeys.syncDate], '2026-11-27');
      expect(map[WidgetStorageKeys.achievementsUnlocked], 4);
      expect(map[WidgetStorageKeys.achievementsTotal], 12);
      expect(map[WidgetStorageKeys.latestAchievement], 'Week Warrior');
      expect(map[WidgetStorageKeys.badgesCount], 5);
      // Caps recent badges at 4 items.
      expect(
        map[WidgetStorageKeys.recentBadges],
        'planner,earlyBird,taskMaster,firstGoal',
      );
      expect(map[WidgetStorageKeys.lastUpdated], '4:05 PM');
    });

    test('signedOut factory produces empty state with cleared values', () {
      final data = WidgetProgressData.signedOut(
        now: DateTime(2026, 11, 27, 9, 30),
      );
      final map = data.toWidgetStorageMap();

      expect(data.isEmptyState, isTrue);
      expect(map[WidgetStorageKeys.isLoggedIn], isFalse);
      expect(map[WidgetStorageKeys.currentStreak], 0);
      expect(map[WidgetStorageKeys.longestStreak], 0);
      expect(map[WidgetStorageKeys.last7Days], '0000000');
      expect(map[WidgetStorageKeys.syncDate], '2026-11-27');
      expect(map[WidgetStorageKeys.achievementsUnlocked], 0);
      expect(map[WidgetStorageKeys.achievementsTotal], 0);
      expect(map[WidgetStorageKeys.latestAchievement], '');
      expect(map[WidgetStorageKeys.badgesCount], 0);
      expect(map[WidgetStorageKeys.recentBadges], '');
      expect(map[WidgetStorageKeys.lastUpdated], '');
    });

    test('new logged-in user with zero progress triggers empty state', () {
      const data = WidgetProgressData(
        isLoggedIn: true,
        currentStreak: 0,
        longestStreak: 0,
        last7DaysCompleted: [false, false, false, false, false, false, false],
        syncDate: '2026-11-27',
        achievementsUnlocked: 0,
        achievementsTotal: 10,
        latestAchievementTitle: '',
        badgesCount: 0,
        recentBadgeIds: [],
        lastUpdatedLabel: '4:05 PM',
      );

      expect(data.isEmptyState, isTrue);
    });

    test('clamps negative numeric values to zero', () {
      const data = WidgetProgressData(
        isLoggedIn: true,
        currentStreak: -3,
        longestStreak: -1,
        last7DaysCompleted: [true],
        syncDate: '2026-11-27',
        achievementsUnlocked: -2,
        achievementsTotal: -5,
        latestAchievementTitle: '  Trimmed Title  ',
        badgesCount: -4,
        recentBadgeIds: [],
        lastUpdatedLabel: ' 10:00 AM ',
      );

      final map = data.toWidgetStorageMap();
      expect(map[WidgetStorageKeys.currentStreak], 0);
      expect(map[WidgetStorageKeys.longestStreak], 0);
      expect(map[WidgetStorageKeys.last7Days], '1000000');
      expect(map[WidgetStorageKeys.achievementsUnlocked], 0);
      expect(map[WidgetStorageKeys.achievementsTotal], 0);
      expect(map[WidgetStorageKeys.latestAchievement], 'Trimmed Title');
      expect(map[WidgetStorageKeys.badgesCount], 0);
      expect(map[WidgetStorageKeys.lastUpdated], '10:00 AM');
    });
  });

  group('WidgetProgressData helpers', () {
    test('buildLast7Days maps motivation_done and task_done over 7-day window', () {
      final today = DateTime(2026, 11, 27);
      final records = <Map<String, dynamic>>[
        {'activity_date': '2026-11-21', 'motivation_done': true, 'task_done': false},
        {'activity_date': '2026-11-22', 'motivation_done': false, 'task_done': false},
        {'activity_date': '2026-11-24', 'motivation_done': false, 'task_done': true},
        {'activity_date': '2026-11-27T12:00:00Z', 'motivation_done': true, 'task_done': true},
      ];

      final days = WidgetProgressData.buildLast7Days(records, today: today);
      // 21(T), 22(F), 23(F), 24(T), 25(F), 26(F), 27(T)
      expect(days, [true, false, false, true, false, false, true]);
    });

    test('selectRecentBadgeIds sorts earned badges newest-first and limits count', () {
      final results = [
        BadgeResult(
          definition: kBadgeDefinitions[0], // firstGoal
          progress: 1,
          earnedAt: DateTime.utc(2026, 1, 10),
        ),
        BadgeResult(
          definition: kBadgeDefinitions[1], // goalSetter
          progress: 5,
          earnedAt: DateTime.utc(2026, 3, 15),
        ),
        BadgeResult(
          definition: kBadgeDefinitions[2], // goalCrusher (locked)
          progress: 2,
          earnedAt: null,
        ),
        BadgeResult(
          definition: kBadgeDefinitions[4], // earlyBird
          progress: 5,
          earnedAt: DateTime.utc(2026, 5, 1),
        ),
        BadgeResult(
          definition: kBadgeDefinitions[6], // noteTaker
          progress: 10,
          earnedAt: DateTime.utc(2026, 4, 20),
        ),
        BadgeResult(
          definition: kBadgeDefinitions[7], // planner
          progress: 10,
          earnedAt: DateTime.utc(2026, 2, 1),
        ),
      ];

      final recent = WidgetProgressData.selectRecentBadgeIds(results, limit: 4);
      expect(recent, ['earlyBird', 'noteTaker', 'goalSetter', 'planner']);
    });

    test('extractLatestAchievementTitle returns most recently earned active title', () {
      final all = [
        {'id': 'a1', 'name': 'First Steps'},
        {'id': 'a2', 'name': 'Consistency King'},
        {'id': 'a3', 'name': 'Goal Master'},
      ];
      final unlocked = [
        {'achievement_id': 'a1', 'earned_at': '2026-01-05T10:00:00Z'},
        {'achievement_id': 'a3', 'earned_at': '2026-04-12T18:30:00Z'},
        {'achievement_id': 'a2', 'earned_at': '2026-02-20T09:15:00Z'},
      ];

      expect(
        WidgetProgressData.extractLatestAchievementTitle(all, unlocked),
        'Goal Master',
      );
    });
  });
}
